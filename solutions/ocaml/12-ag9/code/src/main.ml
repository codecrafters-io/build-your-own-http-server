open Unix

let serve socket =
  let input = in_channel_of_descr socket in
  let output = out_channel_of_descr (dup socket) in
  Fun.protect ~finally:(fun () -> close_in_noerr input; close_out_noerr output) (fun () ->
    try
      while true do
        let request = String.split_on_char ' ' (input_line input) in
        let path = List.nth request 1 in
        let rec headers fields =
          let line = input_line input |> String.trim in
          if line = "" then fields else
          match String.index_opt line ':' with
          | None -> headers fields
          | Some colon -> headers ((String.lowercase_ascii (String.sub line 0 colon), String.trim (String.sub line (colon + 1) (String.length line - colon - 1))) :: fields)
        in
        let fields = headers [] in
        let header key = Option.value (List.assoc_opt key fields) ~default:"" in
        let length = Option.value (int_of_string_opt (header "content-length")) ~default:0 in
        if length > 0 then ignore (really_input_string input length);
        let status, body =
          if String.starts_with ~prefix:"/echo/" path then "200 OK", String.sub path 6 (String.length path - 6)
          else if path = "/user-agent" then "200 OK", header "user-agent"
          else if path = "/" then "200 OK", ""
          else "404 Not Found", ""
        in
        let encoding = if false && header "accept-encoding" = "gzip" then "Content-Encoding: gzip\r\n" else "" in
        let close = String.lowercase_ascii (header "connection") = "close" in
        Printf.fprintf output "HTTP/1.1 %s\r\nContent-Type: text/plain\r\nContent-Length: %d\r\n%s%s\r\n%s" status (String.length body) encoding (if close then "Connection: close\r\n" else "") body;
        flush output;
        if close then raise End_of_file
      done
    with End_of_file | Sys_error _ -> ())

let () =
  let server = socket PF_INET SOCK_STREAM 0 in
  setsockopt server SO_REUSEADDR true;
  bind server (ADDR_INET (inet_addr_of_string "127.0.0.1", 4221));
  listen server 16;
  while true do let client, _ = accept server in serve client done
