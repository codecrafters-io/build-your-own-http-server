package main

import "core:fmt"
import "core:strings"
import "core:sys/posix"

serve :: proc(client: posix.FD) {
    for {
        request := make([dynamic]u8)
        defer delete(request)
        for len(request) < 65536 {
            byte: u8
            if posix.read(client, &byte, 1) <= 0 { return }
            append(&request, byte)
            if len(request) >= 4 && string(request[len(request)-4:]) == "\r\n\r\n" { break }
        }
        if len(request) >= 65536 { return }
        lines := strings.split(string(request[:]), "\r\n")
        defer delete(lines)
        words := strings.fields(lines[0])
        defer delete(words)
        if len(words) < 2 { return }
        path := words[1]
        agent, accept_encoding := "", ""
        closing := false
        for line in lines[1:] {
            colon := strings.index_byte(line, ':')
            if colon < 0 { continue }
            key, value := line[:colon], line[colon+1:]
            name := strings.to_lower(key)
            defer delete(name)
            value = strings.trim_space(value)
            switch name {
            case "user-agent": agent = value
            case "accept-encoding": accept_encoding = value
            case "connection": closing = value == "close"
            }
        }
        status, body := "200 OK", ""
        if strings.has_prefix(path, "/echo/") { body = path[6:] }
        else if path == "/user-agent" { body = agent }
        else if path != "/" { status = "404 Not Found" }
        encoding := ""
        if false && accept_encoding == "gzip" { encoding = "Content-Encoding: gzip\r\n" }
        connection := ""
        if closing { connection = "Connection: close\r\n" }
        response := fmt.aprintf("HTTP/1.1 %s\r\nContent-Type: text/plain\r\nContent-Length: %d\r\n%s%s\r\n%s", status, len(body), encoding, connection, body)
        defer delete(response)
        sent := uint(0)
        for sent < len(response) {
            count := posix.write(client, raw_data(response[sent:]), uint(len(response)-sent))
            if count <= 0 { return }
            sent += uint(count)
        }
        if closing { return }
    }
}

main :: proc() {
    server := posix.socket(posix.AF.INET, posix.Sock.STREAM)
    if server < 0 { return }
    defer posix.close(server)
    reuse: i32 = 1
    posix.setsockopt(server, i32(posix.SOL_SOCKET), posix.Sock_Option.REUSEADDR, &reuse, posix.socklen_t(size_of(reuse)))
    address := posix.sockaddr_in{sin_family = posix.sa_family_t.INET, sin_port = u16be(4221), sin_addr = {}}
    if posix.bind(server, cast(^posix.sockaddr)&address, posix.socklen_t(size_of(address))) != .OK { return }
    if posix.listen(server, 16) != .OK { return }
    for {
        client := posix.accept(server, nil, nil)
        if client < 0 { return }
        serve(client)
        posix.close(client)
    }
}
