/*
 * collector.c -- Universal low-overhead telemetry collector for Active Stylus & Digitizers
 * Emits exactly one single, validated, escaped JSON line per interval.
 * Resource usage: < 0.1% CPU.
 */

#ifndef _GNU_SOURCE
#define _GNU_SOURCE
#endif
#include <dirent.h>
#include <fcntl.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>
#include <ctype.h>
#include <signal.h>

static volatile sig_atomic_t g_running = 1;

static void handle_signal(int sig) {
    (void)sig;
    g_running = 0;
}

static bool read_line(const char *path, char *buf, size_t sz) {
    if (!path || !buf || sz == 0) return false;
    int fd = open(path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW);
    if (fd < 0) return false;
    ssize_t n = read(fd, buf, sz - 1);
    close(fd);
    if (n <= 0) return false;
    buf[n] = '\0';
    char *p = strchr(buf, '\n');
    if (p) *p = '\0';
    p = strchr(buf, '\r');
    if (p) *p = '\0';
    return true;
}

static long read_long(const char *path, long fallback) {
    char buf[64];
    if (!read_line(path, buf, sizeof(buf))) return fallback;
    char *end = NULL;
    long v = strtol(buf, &end, 10);
    return (end && end != buf) ? v : fallback;
}

static void json_escape(const char *in, char *out, size_t out_sz) {
    size_t j = 0;
    if (!in || !out || out_sz == 0) return;
    for (size_t i = 0; in[i] && j + 6 < out_sz; i++) {
        unsigned char c = (unsigned char)in[i];
        if (c == '"') {
            out[j++] = '\\'; out[j++] = '"';
        } else if (c == '\\') {
            out[j++] = '\\'; out[j++] = '\\';
        } else if (c == '\n') {
            out[j++] = '\\'; out[j++] = 'n';
        } else if (c == '\r') {
            out[j++] = '\\'; out[j++] = 'r';
        } else if (c == '\t') {
            out[j++] = '\\'; out[j++] = 't';
        } else if (c >= 32 && c <= 126) {
            out[j++] = (char)c;
        } else if (c >= 128) {
            out[j++] = (char)c;
        } else {
            int written = snprintf(&out[j], out_sz - j, "\\u%04x", c);
            if (written > 0) j += (size_t)written;
        }
    }
    out[j] = '\0';
}

static bool is_bt_pen_connected(char *pen_name, size_t pen_name_sz) {
    DIR *dir = opendir("/sys/class/bluetooth");
    if (!dir) return false;
    struct dirent *e;
    bool connected = false;

    while ((e = readdir(dir)) != NULL) {
        if (strncmp(e->d_name, "hci", 3) != 0) continue;
        char path[1024];
        snprintf(path, sizeof(path), "/sys/class/bluetooth/%s", e->d_name);
        DIR *hdir = opendir(path);
        if (hdir) {
            struct dirent *he;
            while ((he = readdir(hdir)) != NULL) {
                if (strncmp(he->d_name, "hci", 3) == 0 && strchr(he->d_name, ':')) {
                    char name_path[1024];
                    snprintf(name_path, sizeof(name_path), "/sys/class/bluetooth/%s/%s/name", e->d_name, he->d_name);
                    char dev_name[128] = "";
                    if (read_line(name_path, dev_name, sizeof(dev_name)) && strlen(dev_name) > 0) {
                        if (strcasestr(dev_name, "pen") || strcasestr(dev_name, "stylus") ||
                            strcasestr(dev_name, "wacom") || strcasestr(dev_name, "pn579x")) {
                            if (pen_name && pen_name_sz > 0) {
                                snprintf(pen_name, pen_name_sz, "%s", dev_name);
                            }
                            connected = true;
                            break;
                        }
                    }
                }
            }
            closedir(hdir);
        }
        if (connected) break;
    }
    closedir(dir);
    return connected;
}

static bool is_touchscreen_enabled(void) {
    const char *home = getenv("HOME");
    if (!home) return true;
    char path[512];
    snprintf(path, sizeof(path), "%s/.local/state/omarchy/toggles/hypr/touchscreen-disabled-name", home);
    return access(path, F_OK) != 0;
}

static bool is_process_running(const char *proc_name) {
    DIR *dir = opendir("/proc");
    if (!dir) return false;
    struct dirent *e;
    bool found = false;
    uid_t my_uid = getuid();
    while ((e = readdir(dir)) != NULL) {
        if (isdigit(e->d_name[0])) {
            char comm_path[512];
            snprintf(comm_path, sizeof(comm_path), "/proc/%s/comm", e->d_name);
            struct stat st;
            if (stat(comm_path, &st) == 0 && st.st_uid == my_uid) {
                char comm[64] = "";
                if (read_line(comm_path, comm, sizeof(comm))) {
                    if (strcmp(comm, proc_name) == 0) {
                        found = true;
                        break;
                    }
                }
            }
        }
    }
    closedir(dir);
    return found;
}

static void collect_and_print(void) {
    DIR *dir = opendir("/sys/class/power_supply");
    long cap = -1;
    char status[64] = "Disconnected";
    char model[128] = "Active Stylus / Wacom AES";
    bool present = false;
    char bt_name[128] = "";

    if (dir) {
        struct dirent *e;
        while ((e = readdir(dir)) != NULL) {
            bool is_pen_battery = (strncmp(e->d_name, "hid-", 4) == 0) ||
                                  (strcasestr(e->d_name, "wacom") != NULL) ||
                                  (strcasestr(e->d_name, "stylus") != NULL) ||
                                  (strcasestr(e->d_name, "pen") != NULL);

            if (!is_pen_battery) {
                char scope_path[512];
                snprintf(scope_path, sizeof(scope_path), "/sys/class/power_supply/%s/scope", e->d_name);
                char scope[64] = "";
                if (read_line(scope_path, scope, sizeof(scope)) && strcmp(scope, "Device") == 0) {
                    char type_path[512];
                    snprintf(type_path, sizeof(type_path), "/sys/class/power_supply/%s/type", e->d_name);
                    char type[64] = "";
                    if (read_line(type_path, type, sizeof(type)) && strcmp(type, "Battery") == 0) {
                        is_pen_battery = true;
                    }
                }
            }

            if (!is_pen_battery) continue;

            char path[512];
            snprintf(path, sizeof(path), "/sys/class/power_supply/%s/capacity", e->d_name);
            long c = read_long(path, -1);
            if (c >= 0) {
                cap = c;
                present = true;
                snprintf(path, sizeof(path), "/sys/class/power_supply/%s/status", e->d_name);
                read_line(path, status, sizeof(status));
                snprintf(path, sizeof(path), "/sys/class/power_supply/%s/model_name", e->d_name);
                char m[128] = "";
                if (read_line(path, m, sizeof(m)) && strlen(m) > 0) {
                    if (strcasestr(m, "2D1F:5143") || strcasestr(m, "WCOM50C1")) {
                        snprintf(model, sizeof(model), "Dell Active Pen PN579X (Wacom AES)");
                    } else {
                        snprintf(model, sizeof(model), "%s", m);
                    }
                }
                break;
            }
        }
        closedir(dir);
    }

    bool bt_conn = is_bt_pen_connected(bt_name, sizeof(bt_name));
    if (bt_conn) {
        present = true;
        if (strlen(bt_name) > 0) {
            snprintf(model, sizeof(model), "%s", bt_name);
        }
    }

    const char *home = getenv("HOME");
    char single_act[64] = "xournalpp";
    char double_act[64] = "screenshot_region";
    char long_act[64] = "ocr";
    char side_profile[64] = "study";
    char pressure_profile[64] = "medium";
    char output_target[64] = "eDP-1";
    long last_battery = -1;

    if (home) {
        char cfg_path[512];
        snprintf(cfg_path, sizeof(cfg_path), "%s/.config/omarchy/pen-actions.json", home);
        int cfg_fd = open(cfg_path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK);
        if (cfg_fd >= 0) {
            FILE *f = fdopen(cfg_fd, "r");
            if (f) {
                char line[256];
                while (fgets(line, sizeof(line), f)) {
                    char k[64], v[64];
                    long num_val = -1;
                    if (sscanf(line, " \"%63[^\"]\": \"%63[^\"]\"", k, v) == 2) {
                        if (strcmp(k, "single") == 0) snprintf(single_act, sizeof(single_act), "%s", v);
                        else if (strcmp(k, "double") == 0) snprintf(double_act, sizeof(double_act), "%s", v);
                        else if (strcmp(k, "long") == 0) snprintf(long_act, sizeof(long_act), "%s", v);
                        else if (strcmp(k, "side_profile") == 0) snprintf(side_profile, sizeof(side_profile), "%s", v);
                        else if (strcmp(k, "pressure_profile") == 0) snprintf(pressure_profile, sizeof(pressure_profile), "%s", v);
                        else if (strcmp(k, "output_target") == 0) snprintf(output_target, sizeof(output_target), "%s", v);
                    } else if (sscanf(line, " \"%63[^\"]\": %ld", k, &num_val) == 2) {
                        if (strcmp(k, "last_battery") == 0) last_battery = num_val;
                    }
                }
                fclose(f);
            } else {
                close(cfg_fd);
            }
        }
    }

    char esc_status[128], esc_model[256];
    char esc_single[128], esc_double[128], esc_long[128];
    char esc_side[128], esc_pressure[128], esc_output[128];

    json_escape(status, esc_status, sizeof(esc_status));
    json_escape(model, esc_model, sizeof(esc_model));
    json_escape(single_act, esc_single, sizeof(esc_single));
    json_escape(double_act, esc_double, sizeof(esc_double));
    json_escape(long_act, esc_long, sizeof(esc_long));
    json_escape(side_profile, esc_side, sizeof(esc_side));
    json_escape(pressure_profile, esc_pressure, sizeof(esc_pressure));
    json_escape(output_target, esc_output, sizeof(esc_output));

    bool xopp_running = is_process_running("xournalpp");
    bool rnote_running = is_process_running("rnote");

    char out_buf[2048];
    int n = snprintf(out_buf, sizeof(out_buf),
           "{\"present\":%s,\"capacity\":%ld,\"last_battery\":%ld,\"status\":\"%s\",\"model\":\"%s\","
           "\"bt_connected\":%s,\"touchscreen\":%s,\"xopp_running\":%s,\"rnote_running\":%s,"
           "\"side_profile\":\"%s\",\"pressure_profile\":\"%s\",\"output_target\":\"%s\","
           "\"actions\":{\"single\":\"%s\",\"double\":\"%s\",\"long\":\"%s\"}}\n",
           present ? "true" : "false",
           cap,
           last_battery,
           esc_status,
           esc_model,
           bt_conn ? "true" : "false",
           is_touchscreen_enabled() ? "true" : "false",
           xopp_running ? "true" : "false",
           rnote_running ? "true" : "false",
           esc_side,
           esc_pressure,
           esc_output,
           esc_single,
           esc_double,
           esc_long);

    if (n > 0 && (size_t)n < sizeof(out_buf)) {
        fputs(out_buf, stdout);
        fflush(stdout);
    }
}

int main(int argc, char **argv) {
    struct sigaction sa;
    memset(&sa, 0, sizeof(sa));
    sa.sa_handler = handle_signal;
    sigaction(SIGTERM, &sa, NULL);
    sigaction(SIGINT, &sa, NULL);
    sigaction(SIGHUP, &sa, NULL);
    signal(SIGPIPE, SIG_IGN);

    int interval = 3;
    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--interval") == 0 && i + 1 < argc) {
            interval = atoi(argv[++i]);
            if (interval < 1) interval = 1;
            if (interval > 60) interval = 60;
        } else if (strcmp(argv[i], "--once") == 0) {
            collect_and_print();
            return 0;
        }
    }

    while (g_running) {
        collect_and_print();
        for (int s = 0; s < interval && g_running; s++) {
            sleep(1);
        }
    }
    return 0;
}
