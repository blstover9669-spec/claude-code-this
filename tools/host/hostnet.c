/* Sockets for the page runner. Every name leads to this machine: nothing here can reach the internet. */
#include <sys/socket.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <unistd.h>
#include <fcntl.h>
#include <errno.h>
#include <string.h>
int hn_connect(int port) { int s = socket(AF_INET, SOCK_STREAM, 0); struct sockaddr_in a; memset(&a, 0, sizeof a); a.sin_family = AF_INET; a.sin_port = htons(port); a.sin_addr.s_addr = htonl(INADDR_LOOPBACK); if (connect(s, (struct sockaddr *)&a, sizeof a)) { close(s); return -1; } fcntl(s, F_SETFL, O_NONBLOCK); return s; }
int hn_send(int s, const void *d, int n) { int r = (int)send(s, d, n, MSG_NOSIGNAL); return r < 0 && (errno == EAGAIN || errno == EWOULDBLOCK) ? -2 : r; }
int hn_recv(int s, void *d, int n) { int r = (int)recv(s, d, n, 0); return r < 0 && (errno == EAGAIN || errno == EWOULDBLOCK) ? -2 : r; }
void hn_close(int s) { close(s); }
