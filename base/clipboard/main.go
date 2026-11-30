// deskube-clipboard moves text between the session's Wayland clipboard and
// the door, the only caller the operator's NetworkPolicy lets reach its port.
//
//	POST /set   a text/plain body in UTF-8 goes on the clipboard: 204
//	POST /get   the clipboard's text: 200, or 204 when there is none
//
// Nothing else is answered. It writes nothing and logs sizes, never text.
package main

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"io"
	"log"
	"mime"
	"net"
	"net/http"
	"os"
	"os/exec"
	"strconv"
	"strings"
	"syscall"
	"time"
	"unicode/utf8"
)

const (
	maxText = 1 << 20
	// The program that owns the clipboard writes what wl-paste reads, and
	// may never stop or never close.
	callTimeout = 5 * time.Second
	maxTypes    = 64 << 10
	maxStderr   = 1 << 10

	textUTF8  = "text/plain;charset=utf-8"
	textPlain = "text/plain"

	wlCopy  = "/usr/bin/wl-copy"
	wlPaste = "/usr/bin/wl-paste"
	// wl-copy holds what it serves in an unlinked file under TMPDIR for as
	// long as it owns the clipboard: that file system must be memory.
	bufferDir  = "/dev/shm"
	tmpfsMagic = 0x01021994
)

type agent struct {
	env []string
	// One call at a time: an owner that never closes then holds one
	// wl-paste, not one per click.
	slot chan struct{}
}

func main() {
	log.SetFlags(0)
	log.SetPrefix("deskube-clipboard: ")
	port := 8091
	if p := os.Getenv("DESKUBE_CLIPBOARD_PORT"); p != "" {
		n, err := strconv.Atoi(p)
		if err != nil || n < 1 || n > 65535 {
			log.Fatalf("DESKUBE_CLIPBOARD_PORT=%q is not a port", p)
		}
		port = n
	}
	display, runtime := os.Getenv("WAYLAND_DISPLAY"), os.Getenv("XDG_RUNTIME_DIR")
	if display == "" || runtime == "" {
		log.Fatal("no WAYLAND_DISPLAY or XDG_RUNTIME_DIR: desk-session starts this")
	}
	if err := inMemory(bufferDir); err != nil {
		log.Printf("%v: /set is refused", err)
	}
	a := &agent{
		// Only what wl-clipboard needs: both run cat from PATH.
		env: []string{
			"PATH=/usr/bin",
			"WAYLAND_DISPLAY=" + display,
			"XDG_RUNTIME_DIR=" + runtime,
			"TMPDIR=" + bufferDir,
		},
		slot: make(chan struct{}, 1),
	}
	ln, err := net.Listen("tcp4", net.JoinHostPort("0.0.0.0", strconv.Itoa(port)))
	if err != nil {
		log.Fatal(err)
	}
	srv := &http.Server{
		Handler:           a,
		ReadHeaderTimeout: 5 * time.Second,
		ReadTimeout:       10 * time.Second,
		WriteTimeout:      25 * time.Second,
		IdleTimeout:       time.Minute,
		MaxHeaderBytes:    16 << 10,
		// Or OPTIONS * would be answered 200.
		DisableGeneralOptionsHandler: true,
	}
	log.Printf("listening on %s", ln.Addr())
	log.Fatal(srv.Serve(ln))
}

func (a *agent) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	start := time.Now()
	h := w.Header()
	h.Set("Cache-Control", "no-store")
	h.Set("X-Content-Type-Options", "nosniff")
	var call func(http.ResponseWriter, *http.Request) (status, in int, text []byte, err error)
	switch r.URL.Path {
	case "/set":
		call = a.set
	case "/get":
		call = a.get
	default:
		http.NotFound(w, r)
		log.Printf("%s %s %q 404", r.RemoteAddr, r.Method, r.URL.Path)
		return
	}
	if r.Method != http.MethodPost {
		h.Set("Allow", http.MethodPost)
		http.Error(w, "method not allowed", http.StatusMethodNotAllowed)
		log.Printf("%s %s %q 405", r.RemoteAddr, r.Method, r.URL.Path)
		return
	}
	status, in, text, err := call(w, r)
	switch status {
	case http.StatusOK:
		h.Set("Content-Type", "text/plain; charset=utf-8")
		h.Set("Content-Length", strconv.Itoa(len(text)))
		w.WriteHeader(status)
		_, _ = w.Write(text)
	case http.StatusNoContent:
		w.WriteHeader(status)
	default:
		http.Error(w, http.StatusText(status), status)
	}
	line := fmt.Sprintf("%s %s %d, %d bytes in, %d bytes out, %d ms",
		r.RemoteAddr, r.URL.Path, status, in, len(text), time.Since(start).Milliseconds())
	if err != nil {
		line += ": " + err.Error()
	}
	log.Print(line)
}

func (a *agent) set(w http.ResponseWriter, r *http.Request) (int, int, []byte, error) {
	mt, params, err := mime.ParseMediaType(r.Header.Get("Content-Type"))
	if err != nil || mt != "text/plain" || (params["charset"] != "" && !strings.EqualFold(params["charset"], "utf-8")) {
		return http.StatusUnsupportedMediaType, 0, nil, errors.New("the body is not text/plain in UTF-8")
	}
	body, err := io.ReadAll(http.MaxBytesReader(w, r.Body, maxText))
	if err != nil {
		var tooBig *http.MaxBytesError
		if errors.As(err, &tooBig) {
			return http.StatusRequestEntityTooLarge, len(body), nil, fmt.Errorf("the body is over %d bytes", maxText)
		}
		return http.StatusBadRequest, len(body), nil, fmt.Errorf("reading the body: %w", err)
	}
	if !utf8.Valid(body) {
		return http.StatusBadRequest, len(body), nil, errors.New("the body is not valid UTF-8")
	}
	if err := inMemory(bufferDir); err != nil {
		return http.StatusServiceUnavailable, len(body), nil, err
	}
	release, err := a.hold(r.Context())
	if err != nil {
		return http.StatusServiceUnavailable, len(body), nil, err
	}
	defer release()
	ctx, cancel := context.WithTimeout(r.Context(), callTimeout)
	defer cancel()
	cmd := a.command(ctx, wlCopy, "--type", textUTF8)
	cmd.Stdin = bytes.NewReader(body)
	// Its child owns the clipboard after it returns and keeps stderr open:
	// a pipe here would never close.
	cmd.Stderr = os.Stderr
	if err := cmd.Run(); err != nil {
		if ctx.Err() != nil {
			return http.StatusGatewayTimeout, len(body), nil, fmt.Errorf("wl-copy: no answer in %v", callTimeout)
		}
		return http.StatusBadGateway, len(body), nil, fmt.Errorf("wl-copy: %w", err)
	}
	return http.StatusNoContent, len(body), nil, nil
}

func (a *agent) get(_ http.ResponseWriter, r *http.Request) (int, int, []byte, error) {
	release, err := a.hold(r.Context())
	if err != nil {
		return http.StatusServiceUnavailable, 0, nil, err
	}
	defer release()
	ctx, cancel := context.WithTimeout(r.Context(), callTimeout)
	defer cancel()
	types, over, stderr, err := a.paste(ctx, maxTypes, "--list-types")
	if over {
		return http.StatusBadGateway, 0, nil, fmt.Errorf("the clipboard offers over %d bytes of type names", maxTypes)
	}
	if err != nil {
		return pasteFailed(ctx, stderr, err)
	}
	// Fixed arguments only: a type name comes from the program that owns
	// the clipboard, and is never passed on.
	want := ""
	for _, t := range strings.Split(string(types), "\n") {
		if t == textUTF8 {
			want = textUTF8
			break
		}
		if t == textPlain {
			want = textPlain
		}
	}
	if want == "" {
		if len(bytes.TrimSpace(types)) == 0 {
			return http.StatusNoContent, 0, nil, nil
		}
		return http.StatusUnsupportedMediaType, 0, nil, errors.New("the clipboard holds no text/plain")
	}
	text, over, stderr, err := a.paste(ctx, maxText, "--no-newline", "--type", want)
	if over {
		return http.StatusRequestEntityTooLarge, 0, nil, fmt.Errorf("the clipboard holds over %d bytes", maxText)
	}
	if err != nil {
		return pasteFailed(ctx, stderr, err)
	}
	if len(text) == 0 {
		return http.StatusNoContent, 0, nil, nil
	}
	if !utf8.Valid(text) {
		return http.StatusUnsupportedMediaType, 0, nil, errors.New("the clipboard's text is not valid UTF-8")
	}
	return http.StatusOK, 0, text, nil
}

func pasteFailed(ctx context.Context, stderr string, err error) (int, int, []byte, error) {
	if ctx.Err() != nil {
		return http.StatusGatewayTimeout, 0, nil, fmt.Errorf("wl-paste: no answer in %v", callTimeout)
	}
	if strings.HasPrefix(stderr, "Nothing is copied") {
		return http.StatusNoContent, 0, nil, nil
	}
	line, _, _ := strings.Cut(stderr, "\n")
	return http.StatusBadGateway, 0, nil, fmt.Errorf("wl-paste: %w: %q", err, line)
}

// paste runs wl-paste and reads at most limit bytes of its output; over
// says it had more, and was killed.
func (a *agent) paste(ctx context.Context, limit int, args ...string) (out []byte, over bool, stderr string, err error) {
	cmd := a.command(ctx, wlPaste, args...)
	errs := &capped{max: maxStderr}
	cmd.Stderr = errs
	pipe, err := cmd.StdoutPipe()
	if err != nil {
		return nil, false, "", err
	}
	if err := cmd.Start(); err != nil {
		return nil, false, "", err
	}
	out, _ = io.ReadAll(io.LimitReader(pipe, int64(limit)+1))
	if len(out) > limit {
		out, over = nil, true
		_ = syscall.Kill(-cmd.Process.Pid, syscall.SIGKILL)
	}
	err = cmd.Wait()
	return out, over, errs.String(), err
}

func (a *agent) command(ctx context.Context, name string, args ...string) *exec.Cmd {
	cmd := exec.CommandContext(ctx, name, args...)
	cmd.Env = a.env
	cmd.Dir = "/"
	// Both copy through a cat of their own, which would outlive them and
	// keep the pipe open: a timeout kills the whole group.
	cmd.SysProcAttr = &syscall.SysProcAttr{Setpgid: true}
	cmd.Cancel = func() error { return syscall.Kill(-cmd.Process.Pid, syscall.SIGKILL) }
	cmd.WaitDelay = time.Second
	return cmd
}

func (a *agent) hold(ctx context.Context) (func(), error) {
	ctx, cancel := context.WithTimeout(ctx, callTimeout)
	defer cancel()
	select {
	case a.slot <- struct{}{}:
		return func() { <-a.slot }, nil
	case <-ctx.Done():
		return nil, errors.New("another call holds the clipboard")
	}
}

func inMemory(dir string) error {
	var fs syscall.Statfs_t
	if err := syscall.Statfs(dir, &fs); err != nil {
		return err
	}
	if fs.Type != tmpfsMagic {
		return fmt.Errorf("%s is not tmpfs", dir)
	}
	return nil
}

// capped keeps the first max bytes written to it and drops the rest.
type capped struct {
	bytes.Buffer
	max int
}

func (c *capped) Write(p []byte) (int, error) {
	if room := c.max - c.Len(); room > 0 {
		c.Buffer.Write(p[:min(len(p), room)])
	}
	return len(p), nil
}
