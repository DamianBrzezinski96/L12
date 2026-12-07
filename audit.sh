#!/bin/bash
umask 077
usage() {
    echo "Użycie: $0 [--quick|--full] [--output KATALOG]"
    echo
    echo "Opcje:"
    echo "  --quick           podstawowy audyt (domyślnie)"
    echo "  --full            szerszy audyt"
    echo "  --output KATALOG  katalog raportów (domyślnie ./reports)"
    echo "  --help            pokaż pomoc"
}
MODE="quick"
OUTPUT_DIR="./reports"
while [ "$#" -gt 0 ]; do
    case "$1" in
        --quick) MODE="quick"; shift ;;
        --full)  MODE="full"; shift ;;
        --output)
            if [ "$#" -lt 2 ]; then
                echo "ERROR: Opcja --output wymaga wartości" >&2
                exit 1
            fi
            OUTPUT_DIR="$2"; shift 2 ;;
        --help) usage; exit 0 ;;
        *)
            echo "ERROR: Nieznana opcja: $1" >&2
            usage >&2
            exit 1 ;;
    esac
done
mkdir -p "${OUTPUT_DIR}"
if [ ! -w "${OUTPUT_DIR}" ]; then
    echo "ERROR: Brak prawa zapisu do katalogu: ${OUTPUT_DIR}" >&2
    exit 1
fi
REPORT_FILE="${OUTPUT_DIR}/audit-$(hostname)-$(date +%F-%H%M%S).txt"

LOG_FILE="${OUTPUT_DIR}/audit.log"
log_message() {
local level="$1"
local message="$2"
echo "$(date -Is) ${level}: ${message}" >> "${LOG_FILE}"
}
log_info()  { log_message "INFO" "$1"; }
log_warn()  { log_message "WARN" "$1"; }
log_error() { log_message "ERROR" "$1"; }


log_info "Start audytu (tryb ${MODE})"

print_section() {
    echo
    echo "=== $1 ==="
}

check_readable_file() {
    local file_path="$1"
    if [ -r "${file_path}" ]; then
        echo "OK: ${file_path} jest czytelny"
    else
        echo "INFO: ${file_path} nie jest czytelny dla tego użytkownika"
    fi
}
{
    echo "=== System Audit ==="
    echo "Tryb: ${MODE}"
echo "===System Audit==="
echo "Hostname: $(hostname)"
echo "OS: $(uname -a)"
echo "Kernel Version: $(uname -r)"
echo "Uptime: $(uptime -p)"

print_section "Zadania cron"
if [ "$(id -u)" -eq 0 ]; then
while IFS=: read -r user _; do
crontab -u "${user}" -l 2>/dev/null && echo "(from ${user})"
done < /etc/passwd
else
echo "INFO: bez roota widać tylko własny crontab (pełny przegląd: sudo)"
crontab -l 2>/dev/null || echo "INFO: brak crontaba dla $(id -un)"
fi
print_section "Pliki SUID"
find /usr/bin /usr/sbin /bin /sbin -perm -4000 -type f 2>/dev/null | sort -u
print_section "Pakiety do aktualizacji"
apt list --upgradable 2>/dev/null | grep -c 'upgradable from'

print_section "Czytelność plików kont"
for f in /etc/passwd /etc/group /etc/shadow; do
    check_readable_file "${f}"
done


print_section "Konta z UID 0"
awk -F: '$3 == 0 { print $1 }' /etc/passwd

print_section "Powłoki logowania"
awk -F: '$7 !~ /(nologin|false)$/ { print $1, $7 }' /etc/passwd

print_section "SSH"
SSH_CONFIG="/etc/ssh/sshd_config"
if [ ! -r "${SSH_CONFIG}" ]; then
    echo "ERROR: Nie można odczytać ${SSH_CONFIG}" >&2
elif grep -q "^PermitRootLogin yes" "${SSH_CONFIG}"; then
    echo "WARN: Wykryto PermitRootLogin yes"
else
    echo "OK: Nie wykryto jawnego PermitRootLogin yes"
fi
} > "${REPORT_FILE}"
echo "Raport zapisany do: ${REPORT_FILE}"

log_info "Koniec audytu. Raport: ${REPORT_FILE}"
 exit 0
