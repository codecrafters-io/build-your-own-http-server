#define _POSIX_C_SOURCE 200809L
#include <arpa/inet.h>
#include <ctype.h>
#include <errno.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

static int send_all(int fd, const char *data, size_t size) {
    while (size) {
        ssize_t count = write(fd, data, size);
        if (count < 0 && errno == EINTR) continue;
        if (count <= 0) return 0;
        data += count; size -= (size_t)count;
    }
    return 1;
}

static char *trim(char *text) {
    while (isspace((unsigned char)*text)) text++;
    size_t size = strlen(text);
    while (size && isspace((unsigned char)text[size - 1])) text[--size] = 0;
    return text;
}

static void serve(int fd) {
    for (;;) {
        char request[65536];
        size_t size = 0;
        while (size < sizeof(request) - 1) {
            ssize_t count = read(fd, request + size, 1);
            if (count < 0 && errno == EINTR) continue;
            if (count <= 0) return;
            size++;
            if (size >= 4 && !memcmp(request + size - 4, "\r\n\r\n", 4)) break;
        }
        if (size == sizeof(request) - 1) return;
        request[size] = 0;
        char *state = NULL, *first = strtok_r(request, "\r\n", &state);
        if (!first) return;
        char *path = strchr(first, ' ');
        if (!path) return;
        path++;
        char *end = strchr(path, ' ');
        if (!end) return;
        *end = 0;
        char *agent = (char *)"", *accept_encoding = (char *)"";
        size_t content_length = 0;
        int closing = 0;
        for (char *line = strtok_r(NULL, "\r\n", &state); line; line = strtok_r(NULL, "\r\n", &state)) {
            char *colon = strchr(line, ':');
            if (!colon) continue;
            *colon = 0;
            for (char *letter = line; *letter; letter++) *letter = (char)tolower((unsigned char)*letter);
            char *value = trim(colon + 1);
            if (!strcmp(line, "user-agent")) agent = value;
            if (!strcmp(line, "accept-encoding")) accept_encoding = value;
            if (!strcmp(line, "connection")) closing = !strcmp(value, "close");
            if (!strcmp(line, "content-length")) content_length = strtoul(value, NULL, 10);
        }
        while (content_length) {
            char buffer[4096];
            ssize_t count = read(fd, buffer, content_length < sizeof(buffer) ? content_length : sizeof(buffer));
            if (count < 0 && errno == EINTR) continue;
            if (count <= 0) return;
            content_length -= (size_t)count;
        }
        const char *status = "200 OK", *body = "";
        if (!strncmp(path, "/echo/", 6)) body = path + 6;
        else if (!strcmp(path, "/user-agent")) body = agent;
        else if (strcmp(path, "/")) status = "404 Not Found";
        const char *encoding = 0 && !strcmp(accept_encoding, "gzip") ? "Content-Encoding: gzip\r\n" : "";
        size_t capacity = strlen(body) + 512;
        char *response = (char *)malloc(capacity);
        if (!response) return;
        int length = snprintf(response, capacity, "HTTP/1.1 %s\r\nContent-Type: text/plain\r\nContent-Length: %zu\r\n%s%s\r\n%s", status, strlen(body), encoding, closing ? "Connection: close\r\n" : "", body);
        int sent = send_all(fd, response, (size_t)length);
        free(response);
        if (!sent || closing) return;
    }
}

int main(void) {
    signal(SIGPIPE, SIG_IGN);
    int server = socket(AF_INET, SOCK_STREAM, 0), reuse = 1;
    if (server < 0) return 1;
    setsockopt(server, SOL_SOCKET, SO_REUSEADDR, &reuse, sizeof(reuse));
    struct sockaddr_in address;
    memset(&address, 0, sizeof(address));
    address.sin_family = AF_INET; address.sin_port = htons(4221); inet_pton(AF_INET, "127.0.0.1", &address.sin_addr);
    if (bind(server, (struct sockaddr *)&address, sizeof(address)) || listen(server, 16)) { perror("listen"); close(server); return 1; }
    for (;;) {
        int client = accept(server, NULL, NULL);
        if (client < 0) { if (errno == EINTR) continue; break; }
        serve(client); close(client);
    }
    close(server);
    return 1;
}
