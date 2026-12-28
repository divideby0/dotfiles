/*
 * Launcher for scripts/backup.sh, run by launchd.
 *
 * macOS privacy (TCC) checks the "responsible" process: for a launchd job
 * that is the job's own executable. If launchd ran /bin/bash directly,
 * Full Disk Access would have to go to bash, i.e. every bash script.
 * Instead launchd runs this small binary, which you grant Full Disk Access
 * once; it spawns (not execs) the script and waits, so restic inherits it.
 *
 * The script path is fixed at build time (install.sh) so the grant can't
 * be pointed at another script. Only auto|home|away are passed through.
 */
#include <spawn.h>
#include <stdio.h>
#include <string.h>
#include <sys/wait.h>

#ifndef BACKUP_SCRIPT
#error "build with -DBACKUP_SCRIPT=\"/path/to/backup.sh\""
#endif

extern char **environ;

int main(int argc, char *argv[]) {
    const char *mode = "auto";
    if (argc > 1) {
        if (strcmp(argv[1], "auto") && strcmp(argv[1], "home") && strcmp(argv[1], "away")) {
            fprintf(stderr, "usage: %s [auto|home|away]\n", argv[0]);
            return 2;
        }
        mode = argv[1];
    }

    char *const args[] = {"/bin/bash", BACKUP_SCRIPT, (char *)mode, NULL};
    pid_t pid;
    int err = posix_spawn(&pid, "/bin/bash", NULL, NULL, args, environ);
    if (err) {
        fprintf(stderr, "backup-launcher: spawn failed: %s\n", strerror(err));
        return 1;
    }

    int status;
    if (waitpid(pid, &status, 0) < 0) {
        perror("backup-launcher: waitpid");
        return 1;
    }
    return WIFEXITED(status) ? WEXITSTATUS(status) : 1;
}
