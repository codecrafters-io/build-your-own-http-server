import gleam/bit_array
import gleam/bytes_tree
import gleam/erlang/process
import gleam/int
import gleam/list
import gleam/option.{None}
import gleam/result
import gleam/string
import glisten

fn header(fields, key) {
  case fields {
    [] -> ""
    [#(name, value), ..rest] -> case name == key {
      True -> value
      False -> header(rest, key)
    }
  }
}

fn frames(buffer, connection) {
  use text <- result.try(bit_array.to_string(buffer))
  case string.split_once(text, "\r\n\r\n") {
    Error(_) -> Ok(buffer)
    Ok(#(head, rest)) -> {
      let lines = string.split(head, "\r\n")
      let first = list.first(lines) |> result.unwrap("")
      let path = string.split(first, " ") |> list.drop(1) |> list.first |> result.unwrap("/")
      let fields = list.filter_map(list.drop(lines, 1), fn(line) {
        string.split_once(line, ":")
        |> result.map(fn(pair) { #(string.lowercase(pair.0), string.trim(pair.1)) })
      })
      let body = case string.starts_with(path, "/echo/"), path == "/user-agent" {
        True, _ -> string.drop_start(path, 6)
        _, True -> header(fields, "user-agent")
        _, _ -> ""
      }
      let status = case path == "/" || string.starts_with(path, "/echo/") || path == "/user-agent" {
        True -> "200 OK"
        False -> "404 Not Found"
      }
      let encoding = case False && header(fields, "accept-encoding") == "gzip" {
        True -> "Content-Encoding: gzip\r\n"
        False -> ""
      }
      let closing = string.lowercase(header(fields, "connection")) == "close"
      let close_header = case closing { True -> "Connection: close\r\n" False -> "" }
      let response = "HTTP/1.1 " <> status <> "\r\nContent-Type: text/plain\r\nContent-Length: "
        <> int.to_string(string.byte_size(body)) <> "\r\n" <> encoding <> close_header <> "\r\n" <> body
      case glisten.send(connection, bytes_tree.from_string(response)) {
        Ok(_) if !closing -> frames(bit_array.from_string(rest), connection)
        _ -> Error(Nil)
      }
    }
  }
}

pub fn main() {
  let assert Ok(_) =
    glisten.new(fn(_connection) { #(<<>>, None) }, fn(buffer, message, connection) {
      case message {
        glisten.Packet(chunk) -> {
          case frames(<<buffer:bits, chunk:bits>>, connection) {
            Ok(remaining) -> glisten.continue(remaining)
            Error(_) -> glisten.stop()
          }
        }
        glisten.User(_) -> glisten.continue(buffer)
      }
    })
    |> glisten.start(4221)
  process.sleep_forever()
}
