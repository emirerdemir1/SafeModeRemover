// safemoderemover - disable/re-enable Sonar Safe Mode (Sonar 1.1.2, arm64)
// Own test device / use at your own risk. Backs up the original library.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <errno.h>
#include <libgen.h>

#define SONAR_LIB      "/usr/lib/Sonar/libsonar.dylib"
#define RES_DIR        "/usr/lib/SafeModeRemover"
#define RES_ORIG       RES_DIR "/libsonar.dylib.orig"
#define RES_PATCHED    RES_DIR "/libsonar.dylib.nosafemode"
#define BACKUP_DIR     "/var/mobile/Library/SafeModeRemover"
#define BACKUP_LIB     BACKUP_DIR "/libsonar.dylib.orig"
#define TMP_NEW        "/usr/lib/Sonar/.libsonar.new"
#define PATCH_OFFSET   0x16b48
#define PATCH_BYTES    "\x00\x00\x80\x52\xc0\x03\x5f\xd6"   // mov w0,#0 ; ret
#define ORIG_BYTES     "\xff\x83\x00\xd1"                     // sub sp,sp,#0x20 (first insn of isSafeMode)

static int copy_file(const char *src, const char *dst, mode_t mode) {
    int in = open(src, O_RDONLY);
    if (in < 0) { fprintf(stderr, "open %s: %s\n", src, strerror(errno)); return -1; }
    int out = open(dst, O_WRONLY | O_CREAT | O_TRUNC, mode);
    if (out < 0) { fprintf(stderr, "open %s: %s\n", dst, strerror(errno)); close(in); return -1; }
    char buf[65536]; ssize_t n;
    while ((n = read(in, buf, sizeof(buf))) > 0) {
        ssize_t off = 0;
        while (off < n) {
            ssize_t w = write(out, buf + off, n - off);
            if (w < 0) { fprintf(stderr, "write %s: %s\n", dst, strerror(errno)); close(in); close(out); return -1; }
            off += w;
        }
    }
    fsync(out); close(in); close(out);
    if (n < 0) { fprintf(stderr, "read %s: %s\n", src, strerror(errno)); return -1; }
    return 0;
}

static int ensure_backup(void) {
    mkdir(BACKUP_DIR, 0755);
    chown(BACKUP_DIR, 0, 0);
    // Backup yalnızca yoksa veya yamalı kopya ise orijinali yaz
    struct stat st;
    if (stat(BACKUP_LIB, &st) == 0 && st.st_size > 250000) return 0;
    if (copy_file(RES_ORIG, BACKUP_LIB, 0600) != 0) return -1;
    chown(BACKUP_LIB, 0, 0);
    return 0;
}

static int install_lib(const char *src) {
    if (copy_file(src, TMP_NEW, 0755) != 0) return -1;
    chown(TMP_NEW, 0, 0);
    chmod(TMP_NEW, 0755);
    if (rename(TMP_NEW, SONAR_LIB) != 0) {
        // rename aynı dosya sisteminde olmalı; olmazsa kopyala
        if (copy_file(src, SONAR_LIB, 0755) != 0) return -1;
        chown(SONAR_LIB, 0, 0);
        chmod(SONAR_LIB, 0755);
        unlink(TMP_NEW);
    }
    return 0;
}

static void respring(void) {
    pid_t pid = fork();
    if (pid == 0) {
        execl("/usr/bin/killall", "killall", "-9", "SpringBoard", (char *)NULL);
        _exit(127);
    }
    if (pid > 0) { int st; waitpid(pid, &st, 0); }
}

static int status(void) {
    struct stat st;
    if (stat(SONAR_LIB, &st) != 0) { printf("Sonar libsonar.dylib bulunamadı\n"); return 1; }
    int fd = open(SONAR_LIB, O_RDONLY);
    unsigned char b[8] = {0};
    int patched = 0;
    if (fd >= 0) {
        if (pread(fd, b, 8, PATCH_OFFSET) == 8 && memcmp(b, PATCH_BYTES, 8) == 0) patched = 1;
        // arm64e/fat dilimde değilse boyuttan anla
        close(fd);
    }
    if (st.st_size < 250000) patched = 1; // yamalı thin arm64 kopya
    struct stat bs;
    int haveBackup = (stat(BACKUP_LIB, &bs) == 0);
    printf("SafeModeRemover: %s (libsonar %lld bayt, backup %s)\n",
           patched ? "ENABLED (Sonar Safe Mode devre dışı)" : "DISABLED (Sonar Safe Mode aktif)",
           (long long)st.st_size, haveBackup ? "var" : "yok");
    return patched ? 0 : 2;
}

int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc < 2) {
            fprintf(stderr, "usage: safemoderemover enable|disable|status [--no-respring]\n");
            return 2;
        }
        NSString *cmd = [NSString stringWithUTF8String:argv[1]];
        BOOL noRespring = NO;
        for (int i = 2; i < argc; i++) if (!strcmp(argv[i], "--no-respring")) noRespring = YES;
        if ([cmd isEqualToString:@"status"]) return status();
        if ([cmd isEqualToString:@"enable"]) {
            if (ensure_backup() != 0) { fprintf(stderr, "backup oluşturulamadı\n"); return 1; }
            if (install_lib(RES_PATCHED) != 0) { fprintf(stderr, "yamalı kütüphane kurulamadı\n"); return 1; }
            printf("SafeModeRemover: Sonar Safe Mode devre dışı bırakıldı.\n");
            if (!noRespring) { printf("SpringBoard respring ediliyor...\n"); fflush(stdout); respring(); }
            return 0;
        }
        if ([cmd isEqualToString:@"disable"]) {
            const char *src = RES_ORIG;
            struct stat st;
            if (stat(BACKUP_LIB, &st) == 0 && st.st_size > 250000) src = BACKUP_LIB;
            if (install_lib(src) != 0) { fprintf(stderr, "orijinal kütüphane geri yüklenemedi\n"); return 1; }
            printf("SafeModeRemover: orijinal Sonar kütüphanesi geri yüklendi (Safe Mode tekrar aktif).\n");
            if (!noRespring) { printf("SpringBoard respring ediliyor...\n"); fflush(stdout); respring(); }
            return 0;
        }
        fprintf(stderr, "bilinmeyen komut: %s\n", argv[1]);
        return 2;
    }
}
