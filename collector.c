/*
 * collector.c -- Coletor universal de baixo custo de dados da Caneta (Wacom AES / MPP / EMR / BLE)
 *
 * Emite uma linha JSON por intervalo.
 * Custo: < 0.1% CPU.
 */

#include <dirent.h>
#include <fcntl.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>
#include <ctype.h>

static bool read_line(const char *path, char *buf, size_t sz) {
    int fd = open(path, O_RDONLY);
    if (fd < 0) return false;
    ssize_t n = read(fd, buf, sz - 1);
    close(fd);
    if (n <= 0) return false;
    buf[n] = '\0';
    char *p = strchr(buf, '\n');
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
    for (size_t i = 0; in[i] && j + 2 < out_sz; i++) {
        if (in[i] == '"' || in[i] == '\\') {
            out[j++] = '\\';
            out[j++] = in[i];
        } else if ((unsigned char)in[i] >= 32) {
            out[j++] = in[i];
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
                    connected = true;
                    char name_path[1024];
                    snprintf(name_path, sizeof(name_path), "/sys/class/bluetooth/%s/%s/name", e->d_name, he->d_name);
                    char dev_name[128] = "";
                    if (read_line(name_path, dev_name, sizeof(dev_name)) && strlen(dev_name) > 0) {
                        if (pen_name && pen_name_sz > 0 && strcasestr(dev_name, "pen")) {
                            snprintf(pen_name, pen_name_sz, "%s", dev_name);
                        }
                    }
                    break;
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
    size_t plen = strlen(proc_name);
    while ((e = readdir(dir)) != NULL) {
        if (isdigit(e->d_name[0])) {
            char comm_path[512];
            snprintf(comm_path, sizeof(comm_path), "/proc/%s/comm", e->d_name);
            char comm[64] = "";
            if (read_line(comm_path, comm, sizeof(comm))) {
                if (strncmp(comm, proc_name, plen) == 0) {
                    found = true;
                    break;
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
        FILE *f = fopen(cfg_path, "r");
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
        }
    }

    char esc_status[128], esc_model[256];
    json_escape(status, esc_status, sizeof(esc_status));
    json_escape(model, esc_model, sizeof(esc_model));

    bool xopp_running = is_process_running("xournalpp");
    bool rnote_running = is_process_running("rnote");

    printf("{\"present\":%s,\"capacity\":%ld,\"last_battery\":%ld,\"status\":\"%s\",\"model\":\"%s\","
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
           side_profile,
           pressure_profile,
           output_target,
           single_act,
           double_act,
           long_act);
    fflush(stdout);
}

int main(int argc, char **argv) {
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

    while (1) {
        collect_and_print();
        sleep(interval);
    }
    return 0;
}
