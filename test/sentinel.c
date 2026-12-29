/* Test-only Linux process canary. Stop before obtaining a key or socket. */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <netdb.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

char *getenv(const char *name) {
    if (!strncmp(name, "APCA_", 5) || !strncmp(name, "ALPACA_", 7))
        _exit(81);
    char *(*next)(const char *) = dlsym(RTLD_NEXT, "getenv");
    return next(name);
}

int socket(int family, int type, int protocol) {
    _exit(82);
}

int getaddrinfo(const char *node, const char *service, const struct addrinfo *hints,
                struct addrinfo **res) {
    _exit(83);
}
