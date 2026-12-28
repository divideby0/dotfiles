/*
 * Launcher for the backup script, run by launchd.
 *
 * macOS privacy (TCC) checks the "responsible" process: for a launchd job
 * that is the job's own executable. If launchd ran /bin/bash directly,
 * Full Disk Access would have to go to bash, i.e. every bash script.
 * Instead launchd runs this small binary, which you grant Full Disk Access
 * once; it spawns (not execs) the script and waits, so restic inherits it.
 *
 * Whoever controls what runs here gets Full Disk Access, so:
 *  - this binary, the script and its tools are root-owned
 *    (scripts/install-backup.sh);
 *  - the caller's environment is discarded;
 *  - it is signed with the hardened runtime, which ignores DYLD_* injection;
 *  - only auto|home|away are passed through.
 */
#include <pwd.h>
#include <spawn.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

#ifndef BACKUP_DIR
#define BACKUP_DIR "/Library/dotfiles-backup"
#endif

int main(int argc, char *argv[]) {
    const char *mode = "auto";
    if (argc > 1) {
        if (strcmp(argv[1], "auto") && strcmp(argv[1], "home") && strcmp(argv[1], "away")) {
            fprintf(stderr, "usage: %s [auto|home|away]\n", argv[0]);
            return 2;
        }
        mode = argv[1];
    }

    struct passwd *pw = getpwuid(getuid());
    if (!pw || getuid() == 0) {
        fprintf(stderr, "backup-launcher: run as your own user\n");
        return 1;
    }

    static char home[1100], user[300], logname[300], tmp[1100], tmpdir[1024];
    snprintf(home, sizeof home, "HOME=%s", pw->pw_dir);
    snprintf(user, sizeof user, "USER=%s", pw->pw_name);
    snprintf(logname, sizeof logname, "LOGNAME=%s", pw->pw_name);
    if (!confstr(_CS_DARWIN_USER_TEMP_DIR, tmpdir, sizeof tmpdir))
        strcpy(tmpdir, "/tmp");
    snprintf(tmp, sizeof tmp, "TMPDIR=%s", tmpdir);
    char *const env[] = {home, user, logname, tmp, "LANG=en_US.UTF-8",
                         "PATH=" BACKUP_DIR "/bin:/usr/bin:/bin:/usr/sbin:/sbin", NULL};

    umask(077);
    if (chdir("/")) {
        perror("backup-launcher: chdir");
        return 1;
    }

    /* -p: ignore BASH_ENV and exported functions */
    char *const args[] = {"/bin/bash", "-p", BACKUP_DIR "/backup.sh", (char *)mode, NULL};
    pid_t pid;
    int err = posix_spawn(&pid, "/bin/bash", NULL, NULL, args, env);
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
