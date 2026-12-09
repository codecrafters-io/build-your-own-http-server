use std::collections::HashMap;
use std::io::{BufRead, BufReader, Read, Write};
use std::net::{TcpListener, TcpStream};

fn serve(mut client: TcpStream) -> std::io::Result<()> {
    let mut reader = BufReader::new(client.try_clone()?);
    loop {
        let mut first = String::new();
        if reader.read_line(&mut first)? == 0 { return Ok(()); }
        let path = first.split_whitespace().nth(1).unwrap_or("/");
        let mut headers = HashMap::new();
        loop {
            let mut line = String::new();
            if reader.read_line(&mut line)? == 0 { return Ok(()); }
            if line == "\r\n" { break; }
            if let Some((key, value)) = line.split_once(':') { headers.insert(key.to_ascii_lowercase(), value.trim().to_owned()); }
        }
        let length: usize = headers.get("content-length").and_then(|value| value.parse().ok()).unwrap_or(0);
        let mut body = vec![0; length];
        reader.read_exact(&mut body)?;
        let (status, body) = if let Some(echo) = path.strip_prefix("/echo/") { ("200 OK", echo) }
            else if path == "/user-agent" { ("200 OK", headers.get("user-agent").map(String::as_str).unwrap_or("")) }
            else if path == "/" { ("200 OK", "") } else { ("404 Not Found", "") };
        let encoding = if false && headers.get("accept-encoding").is_some_and(|value| value == "gzip") { "Content-Encoding: gzip\r\n" } else { "" };
        let closing = headers.get("connection").is_some_and(|value| value.eq_ignore_ascii_case("close"));
        write!(client, "HTTP/1.1 {status}\r\nContent-Type: text/plain\r\nContent-Length: {}\r\n{encoding}{}\r\n{body}", body.len(), if closing { "Connection: close\r\n" } else { "" })?;
        client.flush()?;
        if closing { return Ok(()); }
    }
}

fn main() -> std::io::Result<()> {
    let server = TcpListener::bind("127.0.0.1:4221")?;
    for client in server.incoming() {
        if let Err(error) = serve(client?) { eprintln!("Client error: {error}"); }
    }
    Ok(())
}
