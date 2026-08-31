/*
 * pen-collector.c -- Coletor de baixo custo de dados da Caneta (Wacom AES / Dell PN579X)
 *
 * Emite uma linha JSON por intervalo.
 * Custo: < 0.1% CPU no fanless do Pixelbook Eve.
 */

#define _GNU_SOURCE
#include <dirent.h>
#include <fcntl.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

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

static bool is_bt_connected(void) {
    DIR *dir = opendir("/sys/class/bluetooth");
    if (!dir) return false;
    struct dirent *e;
    bool connected = false;
    while ((e = readdir(dir)) != NULL) {
        if (strncmp(e->d_name, "hci", 3) != 0) continue;
        char path[512];
        snprintf(path, sizeof(path), "/sys/class/bluetooth/%s", e->d_name);
        DIR *hdir = opendir(path);
        if (hdir) {
            struct dirent *he;
            while ((he = readdir(hdir)) != NULL) {
                if (strncmp(he->d_name, "hci", 3) == 0 && strchr(he->d_name, ':')) {
                    connected = true;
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

static void collect_and_print(void) {
    DIR *dir = opendir("/sys/class/power_supply");
    long cap = -1;
    char status[64] = "Desconectada";
    char model[128] = "Dell Active Pen PN579X";
    bool present = false;

    if (dir) {
        struct dirent *e;
        while ((e = readdir(dir)) != NULL) {
            if (strncmp(e->d_name, "hid-", 4) != 0) continue;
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
                    snprintf(model, sizeof(model), "%s", m);
                }
                break;
            }
        }
        closedir(dir);
    }

    bool bt_conn = is_bt_connected();
    if (bt_conn) {
        present = true;
    }

    const char *home = getenv("HOME");
    char single_act[64] = "xournalpp";
    char double_act[64] = "screenshot_region";
    char long_act[64] = "ocr";
    char side_profile[64] = "study";

    if (home) {
        char cfg_path[512];
        snprintf(cfg_path, sizeof(cfg_path), "%s/.config/omarchy/pen-actions.json", home);
        FILE *f = fopen(cfg_path, "r");
        if (f) {
            char line[256];
            while (fgets(line, sizeof(line), f)) {
                char k[64], v[64];
                if (sscanf(line, " \"%63[^\"]\": \"%63[^\"]\"", k, v) == 2) {
                    if (strcmp(k, "single") == 0) snprintf(single_act, sizeof(single_act), "%s", v);
                    else if (strcmp(k, "double") == 0) snprintf(double_act, sizeof(double_act), "%s", v);
                    else if (strcmp(k, "long") == 0) snprintf(long_act, sizeof(long_act), "%s", v);
                    else if (strcmp(k, "side_profile") == 0) snprintf(side_profile, sizeof(side_profile), "%s", v);
                }
            }
            fclose(f);
        }
    }

    char esc_status[128], esc_model[256];
    json_escape(status, esc_status, sizeof(esc_status));
    json_escape(model, esc_model, sizeof(esc_model));

    printf("{\"present\":%s,\"capacity\":%ld,\"status\":\"%s\",\"model\":\"%s\","
           "\"bt_connected\":%s,\"touchscreen\":%s,\"side_profile\":\"%s\","
           "\"actions\":{\"single\":\"%s\",\"double\":\"%s\",\"long\":\"%s\"}}\n",
           present ? "true" : "false",
           cap,
           esc_status,
           esc_model,
           bt_conn ? "true" : "false",
           is_touchscreen_enabled() ? "true" : "false",
           side_profile,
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
