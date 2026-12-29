/* Check the inherited descriptor before the threaded GHC runtime can reuse
 * a closed stdout for its timer. By Haskell main, fd 1 may look open again. */
#include <fcntl.h>
#include <stdlib.h>
#include <unistd.h>

__attribute__((constructor))
static void require_stdout(void) {
    int flags = fcntl(STDOUT_FILENO, F_GETFL);
    if (flags == -1 || (flags & O_ACCMODE) == O_RDONLY)
        _exit(EXIT_FAILURE);
}
