package main

import (
	"bufio"
	"fmt"
	"io"
	"log"
	"net"
	"strconv"
	"strings"
)

func serve(client net.Conn) error {
	defer client.Close()
	reader := bufio.NewReader(client)
	for {
		first, err := reader.ReadString('\n')
		if err == io.EOF {
			return nil
		}
		if err != nil {
			return err
		}
		words := strings.Fields(first)
		if len(words) < 2 {
			return fmt.Errorf("invalid request")
		}
		path := words[1]
		headers := map[string]string{}
		for {
			line, err := reader.ReadString('\n')
			if err != nil {
				return err
			}
			if line == "\r\n" {
				break
			}
			key, value, ok := strings.Cut(line, ":")
			if ok {
				headers[strings.ToLower(key)] = strings.TrimSpace(value)
			}
		}
		if text, present := headers["content-length"]; present {
			length, err := strconv.ParseInt(text, 10, 64)
			if err != nil || length < 0 {
				return fmt.Errorf("invalid content length")
			}
			if _, err := io.CopyN(io.Discard, reader, length); err != nil {
				return err
			}
		}
		body, status := "", "200 OK"
		switch {
		case strings.HasPrefix(path, "/echo/"):
			body = path[6:]
		case path == "/user-agent":
			body = headers["user-agent"]
		case path != "/":
			status = "404 Not Found"
		}
		encoding := ""
		if false && headers["accept-encoding"] == "gzip" {
			encoding = "Content-Encoding: gzip\r\n"
		}
		closing := strings.EqualFold(headers["connection"], "close")
		connection := ""
		if closing {
			connection = "Connection: close\r\n"
		}
		if _, err := fmt.Fprintf(client, "HTTP/1.1 %s\r\nContent-Type: text/plain\r\nContent-Length: %d\r\n%s%s\r\n%s", status, len(body), encoding, connection, body); err != nil {
			return err
		}
		if closing {
			return nil
		}
	}
}

func main() {
	listener, err := net.Listen("tcp", "127.0.0.1:4221")
	if err != nil {
		log.Fatal(err)
	}
	defer listener.Close()
	for {
		client, err := listener.Accept()
		if err != nil {
			log.Fatal(err)
		}
		if err := serve(client); err != nil {
			log.Print(err)
		}
	}
}
