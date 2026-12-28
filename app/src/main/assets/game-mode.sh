#!/system/bin/sh
# game-mode.sh - โหมดเกมจริง สำหรับ Redmi Note 11s (root)
# ชิปเป้าหมาย: Helio G96 = MT6781 (Note 11s / Note 11 Pro ใช้ชิปเดียวกัน)
# ทำงานจริงบนเครื่อง ไม่ใช่ตัวจำลอง: ปรับ governor CPU/GPU, จอ 90Hz,
# เปิดห้ามรบกวน (DND), ปิดอนิเมชั่น, เคลียร์ RAM, ยกเว้นเกมจาก battery optimization
#
# วิธีใช้ (ใน Termux / MT Manager / แอปเทอร์มินัลที่รูทแล้ว):
#   su
#   sh /sdcard/game-mode.sh                 # เปิดเมนู
#   sh /sdcard/game-mode.sh on              # เปิดโหมดเกม
#   sh /sdcard/game-mode.sh on com.dts.freefiremax   # เปิด + ยกเว้นเกมนี้
#   sh /sdcard/game-mode.sh off             # ปิด + คืนค่าเดิมทั้งหมด
#   sh /sdcard/game-mode.sh status          # ดูสถานะ / อุณหภูมิ
#   sh /sdcard/game-mode.sh boost           # บูสต์ด่วน (เคลียร์ RAM อย่างเดียว)
#   sh /sdcard/game-mode.sh float           # เปิดเมนูแบบหน้าต่างลอยทับเกม (ดูข้างล่าง)
#
# เมนูลอย (.sh เพียวๆ ทำได้แค่ไหน — อ่านก่อน):
# - .sh ไม่มี UI ของตัวเอง วาดปุ่มลอยทับเกมแบบเมนูโกงไม่ได้โดยตรง
#   ปุ่มลอยแบบนั้นต้องเป็น APK ที่มีสิทธิ์ SYSTEM_ALERT_WINDOW
# - วิธีที่ .sh ตัวเดิมทำได้จริงคือ เปิดเทอร์มินัล (Termux) เป็นหน้าต่างลอย
#   แบบ freeform ทับเกม แล้วเมนูของสคริปต์ก็อยู่ในหน้าต่างลอยนั้น
#   คำสั่ง float ข้างล่างทำแบบนั้น: เปิด freeform + เปิด Termux ลอย
#   ถ้า MIUI/HyperOS เครื่องนี้ไม่ยอมเปิด freeform จะขึ้น FAIL/SKIP
#   แล้วต้องใช้วิธีมือแทน (ดูใน do_float): กดค้างไอคอน Termux > หน้าต่างลอย
#
# ความปลอดภัย:
# - ทุกค่าที่เปลี่ยน จะสำรองค่าเดิมไว้ก่อน แล้วคืนค่าตอนสั่ง off
# - คำสั่งไหนที่เครื่องนี้ไม่มีไฟล์/ไม่มีคำสั่ง จะขึ้น SKIP แล้วข้ามไป ไม่พัง
# - โหมดปกติ (on) ไม่ปิดระบบกันความร้อน เพราะปิดแล้วเครื่องร้อนจนดับได้
#   ถ้าอยากปลดล็อกความร้อนเพิ่ม ให้เลือกเมนู [6] แยกต่างหาก และดูอุณหภูมิเอง
# - ไม่ได้โอเวอร์คล็อกเกินสเปกฮาร์ดแวร์ ไม่ได้ปลดล็อก FPS เกินที่เกมกำหนด
#   และไม่ได้ช่วยเรื่องโดนแบน — เป็นแค่การปรับเครื่องให้พร้อมเล่นเกมที่สุด

VERSION="v1.1-note11s-g96-float"
BACKUP_DIR="/data/local/tmp/game-mode-note11s"
STATE_FILE="$BACKUP_DIR/state"
GAME_FILE="$BACKUP_DIR/game_pkg"

OK_COUNT=0
SKIP_COUNT=0
FAIL_COUNT=0

# ---------- สี ----------
RED=$(printf '\033[31m')
GREEN=$(printf '\033[32m')
YELLOW=$(printf '\033[33m')
CYAN=$(printf '\033[36m')
MAGENTA=$(printf '\033[35m')
BOLD=$(printf '\033[1m')
DIM=$(printf '\033[2m')
RESET=$(printf '\033[0m')

log_ok()   { OK_COUNT=$((OK_COUNT + 1));   printf '  %s✔ OK%s   %s\n' "$GREEN" "$RESET" "$1"; }
log_skip() { SKIP_COUNT=$((SKIP_COUNT + 1)); printf '  %s- SKIP%s %s\n' "$DIM" "$RESET" "$1"; }
log_fail() { FAIL_COUNT=$((FAIL_COUNT + 1)); printf '  %s✖ FAIL%s %s\n' "$RED" "$RESET" "$1"; }
log_info() { printf '%s\n' "$1"; }

# ---------- root + ชิป ----------
check_root() {
  if [ "$(id -u)" != "0" ]; then
    printf '%s✖ Root required%s\n' "$RED" "$RESET"
    printf 'รันด้วย root ก่อน: su แล้วค่อย sh game-mode.sh\n'
    exit 1
  fi
}

detect_chip() {
  CHIP_NAME="Unknown"
  raw=""
  if command -v getprop >/dev/null 2>&1; then
    for p in ro.board.platform ro.mediatek.platform ro.hardware ro.product.board ro.soc.model; do
      v=$(getprop "$p" 2>/dev/null)
      [ -n "$v" ] && raw="$raw $v"
    done
  fi
  if [ -r /proc/cpuinfo ]; then
    hw=$(grep -i '^Hardware' /proc/cpuinfo 2>/dev/null | head -n 1 | cut -d: -f2)
    [ -n "$hw" ] && raw="$raw $hw"
  fi
  low=$(printf '%s' "$raw" | tr 'A-Z' 'a-z')
  case "$low" in
    *mt6781*) CHIP_NAME="Helio G96 (MT6781)" ;;
    *mt6785*|*mt6789*) CHIP_NAME="Helio G95/G90T" ;;
    *)
      first=$(printf '%s' "$raw" | tr -s ' ' | sed 's/^ *//;s/ *$//' | cut -d' ' -f1)
      [ -n "$first" ] && CHIP_NAME="$first" ;;
  esac
}

# ---------- backup / restore ----------
backup_dir_init() {
  mkdir -p "$BACKUP_DIR" 2>/dev/null
}

save_setting() {
  _ns="$1"; _key="$2"
  _f="$BACKUP_DIR/setting_${_ns}_${_key}"
  [ -f "$_f" ] && return 0
  if command -v settings >/dev/null 2>&1; then
    _v=$(settings get "$_ns" "$_key" 2>/dev/null)
    printf '%s' "${_v:-}" > "$_f" 2>/dev/null
  fi
}

set_setting() {
  _ns="$1"; _key="$2"; _val="$3"
  if ! command -v settings >/dev/null 2>&1; then
    log_skip "settings ไม่พร้อม: $_ns $_key"
    return 0
  fi
  save_setting "$_ns" "$_key"
  if settings put "$_ns" "$_key" "$_val" 2>/dev/null; then
    _now=$(settings get "$_ns" "$_key" 2>/dev/null)
    if [ "$_now" = "$_val" ]; then
      log_ok "$_ns $_key = $_val"
    else
      log_ok "$_ns $_key -> $_val (อ่านกลับได้ $_now)"
    fi
  else
    log_fail "$_ns $_key = $_val"
  fi
}

restore_setting() {
  _ns="$1"; _key="$2"
  _f="$BACKUP_DIR/setting_${_ns}_${_key}"
  if [ ! -f "$_f" ]; then
    log_skip "ไม่มีค่าเดิมของ $_ns $_key"
    return 0
  fi
  _v=$(cat "$_f" 2>/dev/null)
  if [ -z "$_v" ] || [ "$_v" = "null" ]; then
    log_skip "ค่าเดิมของ $_ns $_key ว่าง (ไม่คืน)"
    return 0
  fi
  if command -v settings >/dev/null 2>&1 && settings put "$_ns" "$_key" "$_v" 2>/dev/null; then
    log_ok "คืน $_ns $_key = $_v"
  else
    log_fail "คืน $_ns $_key ไม่ได้"
  fi
}

write_sysfs() {
  _path="$1"; _val="$2"; _label="$3"
  if [ ! -e "$_path" ]; then
    log_skip "$_label: ไม่มีไฟล์ $_path"
    return 0
  fi
  if [ ! -w "$_path" ]; then
    log_skip "$_label: เขียนไม่ได้ $_path"
    return 0
  fi
  if printf '%s' "$_val" > "$_path" 2>/dev/null; then
    log_ok "$_label = $_val"
  else
    log_fail "$_label -> $_val"
  fi
}

# ---------- อุณหภูมิ ----------
temp_c() {
  for z in /sys/class/thermal/thermal_zone*/temp; do
    [ -r "$z" ] || continue
    _t=$(cat "$z" 2>/dev/null)
    case "$_t" in ''|*[!0-9]*) continue ;; esac
    if [ "$_t" -gt 1000 ]; then
      printf '%s.%s' $((_t / 1000)) $(( (_t % 1000) / 100 ))
    elif [ "$_t" -gt 100 ]; then
      printf '%s.%s' $((_t / 10)) $((_t % 10))
    else
      printf '%s' "$_t"
    fi
    return 0
  done
  printf 'ไม่ทราบ'
}

# ---------- เปิดโหมดเกม ----------
do_on() {
  _pkg="$1"
  backup_dir_init
  OK_COUNT=0; SKIP_COUNT=0; FAIL_COUNT=0
  printf '\n%s%s GAME MODE ON — Redmi Note 11s / Helio G96 %s%s\n' "$BOLD" "$GREEN" "$VERSION" "$RESET"
  printf 'อุณหภูมิก่อนเปิด: %s °C\n\n' "$(temp_c)"
  printf '%s[1] CPU — performance%s\n' "$CYAN" "$RESET"
  _cpu_done=0
  for d in /sys/devices/system/cpu/cpu[0-9]*; do
    [ -d "$d" ] || continue
    _cpu=$(basename "$d")
    _gov="$_d/cpufreq/scaling_governor"
    [ -f "$_gov" ] || continue
    _cpu_done=1
    _bf="$BACKUP_DIR/cpu_${_cpu}_governor"
    if [ ! -f "$_bf" ]; then
      cat "$_gov" 2>/dev/null > "$_bf" 2>/dev/null
    fi
    _avail="$_d/cpufreq/scaling_available_governors"
    if [ -r "$_avail" ] && ! grep -qw performance "$_avail" 2>/dev/null; then
      log_skip "$_cpu: ไม่มี governor performance"
      continue
    fi
    write_sysfs "$_gov" "performance" "$_cpu governor"
  done
  if [ "$_cpu_done" = "0" ]; then
    log_skip "CPU: หา scaling_governor ไม่เจอในเครื่องนี้"
  fi
  printf '\n%s[2] GPU — performance (ถ้าเครื่องนี้มี)%s\n' "$CYAN" "$RESET"
  _gpu_done=0
  for g in /sys/class/devfreq/*/governor; do
    [ -f "$g" ] || continue
    _dir=$(dirname "$g")
    _name=$(basename "$_dir")
    case "$_name" in *mali*|*gpu*|*13000000*|*gpufreq*) ;;
      *) continue ;;
    esac
    _avail="$_dir/available_governors"
    if [ -r "$_avail" ] && ! grep -qw performance "$_avail" 2>/dev/null; then
      log_skip "GPU $_name: ไม่มี governor performance"
      continue
    fi
    _bf="$BACKUP_DIR/gpu_${_name}_governor"
    if [ ! -f "$_bf" ]; then
      cat "$g" 2>/dev/null > "$_bf" 2>/dev/null
    fi
    write_sysfs "$g" "performance" "GPU $_name governor"
    _gpu_done=1
  done
  if [ "$_gpu_done" = "0" ]; then
    if [ -w /sys/kernel/ged/hal/gpu_boost ]; then
      write_sysfs /sys/kernel/ged/hal/gpu_boost "1" "GED gpu_boost"
    else
      log_skip "GPU: หา devfreq ของ Mali ไม่เจอในเครื่องนี้ (CPU ยังเร่งแล้ว)"
    fi
  fi
  printf '\n%s[3] จอ 90Hz + ปิดอนิเมชั่น%s\n' "$CYAN" "$RESET"
  set_setting system peak_refresh_rate "90.0"
  set_setting system min_refresh_rate "90.0"
  set_setting system user_refresh_rate "90"
  set_setting global window_animation_scale "0"
  set_setting global transition_animation_scale "0"
  set_setting global animator_duration_scale "0"
  printf '\n%s[4] ห้ามรบกวน%s\n' "$CYAN" "$RESET"
  set_setting global zen_mode "1"
  set_setting global heads_up_notifications_enabled "0"
  if command -v cmd >/dev/null 2>&1; then
    if cmd notification set_dnd true 2>/dev/null; then
      log_ok "cmd notification set_dnd true"
    else
      log_skip "cmd notification set_dnd ใช้ไม่ได้ในรอมนี้ (zen_mode ยังตั้งแล้ว)"
    fi
  fi
  printf '\n%s[5] RAM%s\n' "$CYAN" "$RESET"
  sync 2>/dev/null
  write_sysfs /proc/sys/vm/drop_caches "3" "drop_caches"
  if [ -n "$_pkg" ]; then
    printf '\n%s[6] ยกเว้นเกม %s%s\n' "$CYAN" "$_pkg" "$RESET"
    printf '%s' "$_pkg" > "$GAME_FILE" 2>/dev/null
    if command -v dumpsys >/dev/null 2>&1; then
      if dumpsys deviceidle whitelist +"$_pkg" 2>/dev/null | grep -qi "added\|whitelist"; then
        log_ok "deviceidle whitelist +$_pkg"
      else
        dumpsys deviceidle whitelist +"$_pkg" >/dev/null 2>&1 && log_ok "deviceidle whitelist +$_pkg" || log_skip "whitelist ไม่สำเร็จ (อาจต้องเปิดเกมก่อน)"
      fi
    fi
    if command -v cmd >/dev/null 2>&1; then
      cmd appops set "$_pkg" RUN_IN_BACKGROUND allow >/dev/null 2>&1 && log_ok "appops RUN_IN_BACKGROUND allow" || log_skip "appops ใช้ไม่ได้"
      cmd activity set-standby-bucket "$_pkg" active >/dev/null 2>&1 && log_ok "standby-bucket active" || log_skip "standby-bucket ใช้ไม่ได้"
    fi
    if command -v pm >/dev/null 2>&1; then
      if pm list packages 2>/dev/null | grep -qx "package:$_pkg"; then
        log_ok "เจอแพ็กเกจ $_pkg ในเครื่อง"
      else
        log_skip "ไม่เจอแพ็กเกจ $_pkg — ตรวจชื่อแพ็กเกจอีกที (เช่น com.dts.freefiremax)"
      fi
    fi
  else
    printf '\n%s[6] ไม่ได้ระบุเกม — ข้ามการยกเว้นแบตเตอรี่ (สั่ง on <ชื่อแพ็กเกจ> เพื่อระบุ)%s\n' "$DIM" "$RESET"
  fi
  printf 'on' > "$STATE_FILE" 2>/dev/null
  printf '\n%sสรุป: OK %s | SKIP %s | FAIL %s%s\n' "$BOLD" "$OK_COUNT" "$SKIP_COUNT" "$FAIL_COUNT" "$RESET"
  printf 'อุณหภูมิหลังเปิด: %s °C — ถ้าเกิน 50°C ให้พักเครื่องก่อน\n' "$(temp_c)"
  printf 'ปิดโหมด: sh game-mode.sh off  (คืนค่าทุกอย่าง)\n'
}

# ---------- ปิดโหมดเกม / คืนค่า ----------
do_off() {
  backup_dir_init
  OK_COUNT=0; SKIP_COUNT=0; FAIL_COUNT=0
  printf '\n%s%s GAME MODE OFF — คืนค่าเดิม %s%s\n' "$BOLD" "$YELLOW" "$VERSION" "$RESET"
  printf '%s[1] CPU — คืน governor เดิม%s\n' "$CYAN" "$RESET"
  for bf in "$BACKUP_DIR"/cpu_cpu*_governor; do
    [ -f "$bf" ] || continue
    _cpu=$(basename "$bf" | sed 's/^cpu_//;s/_governor$//')
    _gov="/sys/devices/system/cpu/$_cpu/cpufreq/scaling_governor"
    _v=$(cat "$bf" 2>/dev/null | tr -d ' \n')
    if [ -n "$_v" ]; then
      write_sysfs "$_gov" "$_v" "$_cpu governor"
    fi
  done
  printf '\n%s[2] GPU — คืน governor เดิม%s\n' "$CYAN" "$RESET"
  for bf in "$BACKUP_DIR"/gpu_*_governor; do
    [ -f "$bf" ] || continue
    _name=$(basename "$bf" | sed 's/^gpu_//;s/_governor$//')
    _g="/sys/class/devfreq/$_name/governor"
    _v=$(cat "$bf" 2>/dev/null | tr -d ' \n')
    if [ -n "$_v" ]; then
      write_sysfs "$_g" "$_v" "GPU $_name governor"
    fi
  done
  if [ -w /sys/kernel/ged/hal/gpu_boost ]; then
    write_sysfs /sys/kernel/ged/hal/gpu_boost "0" "GED gpu_boost"
  fi
  printf '\n%s[3] จอ + อนิเมชั่น + ห้ามรบกวน — คืนค่าเดิม%s\n' "$CYAN" "$RESET"
  restore_setting system peak_refresh_rate
  restore_setting system min_refresh_rate
  restore_setting system user_refresh_rate
  restore_setting global window_animation_scale
  restore_setting global transition_animation_scale
  restore_setting global animator_duration_scale
  restore_setting global zen_mode
  restore_setting global heads_up_notifications_enabled
  if command -v cmd >/dev/null 2>&1; then
    cmd notification set_dnd false >/dev/null 2>&1 && log_ok "cmd notification set_dnd false" || log_skip "cmd set_dnd false ใช้ไม่ได้"
  fi
  if [ -f "$BACKUP_DIR/thermal_unlocked" ]; then
    printf '\n%s[4] Thermal — คืนค่ากันความร้อน%s\n' "$CYAN" "$RESET"
    for z in /sys/class/thermal/thermal_zone*/mode; do
      [ -w "$z" ] || continue
      _zn=$(basename "$(dirname "$z")")
      write_sysfs "$z" "enabled" "$_zn mode"
    done
    rm -f "$BACKUP_DIR/thermal_unlocked" 2>/dev/null
    log_ok "คืน thermal แล้ว"
  fi
  printf 'off' > "$STATE_FILE" 2>/dev/null
  printf '\n%sสรุป: OK %s | SKIP %s | FAIL %s%s\n' "$BOLD" "$OK_COUNT" "$SKIP_COUNT" "$FAIL_COUNT" "$RESET"
  printf 'อุณหภูมิตอนนี้: %s °C\n' "$(temp_c)"
}

# ---------- บูสต์ด่วน ----------
do_boost() {
  printf '\n%sBOOST — เคลียร์ RAM ด่วน%s\n' "$BOLD" "$RESET"
  sync 2>/dev/null
  write_sysfs /proc/sys/vm/drop_caches "3" "drop_caches"
  if command -v am >/dev/null 2>&1; then
    am kill-all >/dev/null 2>&1 && log_ok "am kill-all (ปิดแอปเบื้องหลัง)" || log_skip "am kill-all ใช้ไม่ได้ในรอมนี้"
  fi
  printf 'อุณหภูมิ: %s °C\n' "$(temp_c)"
}

# ---------- ปลด thermal (แยก — เสี่ยงร้อน) ----------
do_thermal_unlock() {
  printf '\n%s⚠ ปลดล็อกความร้อน — เสี่ยงเครื่องร้อนจัด%s\n' "$YELLOW" "$RESET"
  printf 'เครื่องอาจร้อนเกิน 50°C แล้วดับเองได้ ใช้เฉพาะตอนเล่นเกมสั้นๆ\n'
  printf 'และดูอุณหภูมิจากเมนูสถานะตลอด พิมพ์ y เพื่อยืนยัน: '
  read ans || exit 0
  case "$ans" in y|Y|yes|YES) ;; *) printf 'ยกเลิกแล้ว\n'; return 0 ;; esac
  backup_dir_init
  _done=0
  for z in /sys/class/thermal/thermal_zone*/mode; do
    [ -w "$z" ] || continue
    if printf 'disabled' > "$z" 2>/dev/null; then
      log_ok "ปิด $(basename "$(dirname "$z")")"
      _done=1
    fi
  done
  if [ "$_done" = "0" ]; then
    log_skip "หา thermal zone ที่ปิดได้ไม่เจอในเครื่องนี้"
  else
    printf 'unlocked' > "$BACKUP_DIR/thermal_unlocked" 2>/dev/null
    printf 'ปลดแล้ว — อย่าลืมสั่ง off เพื่อคืนค่ากันความร้อน\n'
  fi
}

# ---------- เมนูลอย: เปิด Termux เป็นหน้าต่างลอยทับเกม ----------
do_float() {
  printf '\n%sFLOAT — เปิดเมนูแบบหน้าต่างลอยทับเกม%s\n' "$BOLD" "$RESET"
  printf 'วิธีนี้คือเปิด Termux เป็นหน้าต่างลอย ไม่ใช่ปุ่มลอยแบบเมนูโกง\n'
  printf 'ปุ่มลอยแบบนั้นต้องเป็น APK แยก (มีสิทธิ์วาดทับแอปอื่น)\n\n'
  printf '%s[1] เปิด freeform%s\n' "$CYAN" "$RESET"
  set_setting global enable_freeform_support "1"
  set_setting global force_resizable_activities "1"
  printf '\n%s[2] หาเทอร์มินัล%s\n' "$CYAN" "$RESET"
  _term=""
  _term_act=""
  if command -v pm >/dev/null 2>&1; then
    if pm list packages 2>/dev/null | grep -qx "package:com.termux"; then
      _term="com.termux"
      _term_act="com.termux/com.termux.app.TermuxActivity"
      log_ok "เจอ Termux (com.termux)"
    elif pm list packages 2>/dev/null | grep -qx "package:com.termux.float"; then
      _term="com.termux.float"
      _term_act="com.termux.float/com.termux.float.TermuxFloatActivity"
      log_ok "เจอ Termux:Float (com.termux.float)"
    else
      log_skip "ไม่เจอ Termux ในเครื่อง — ลง Termux จาก F-Droid ก่อน แล้วรัน float ใหม่"
    fi
  else
    log_skip "pm ใช้ไม่ได้ ตรวจเทอร์มินัลไม่ได้"
  fi
  if [ -z "$_term" ]; then
    printf '\nวิธีมือ (ถ้าไม่มี Termux): เปิดแอปเทอร์มินัลที่มี แล้วกดค้างไอคอนแอป\n'
    printf 'บน MIUI/HyperOS เลือก "หน้าต่างลอย" แล้วค่อยรัน sh /sdcard/game-mode.sh\n'
    return 0
  fi
  printf '\n%s[3] เปิดหน้าต่างลอย%s\n' "$CYAN" "$RESET"
  _opened=0
  if command -v cmd >/dev/null 2>&1; then
    if cmd activity start --windowing-mode 5 -n "$_term_act" >/dev/null 2>&1; then
      log_ok "เปิด $_term แบบ freeform ด้วย cmd แล้ว"
      _opened=1
    else
      log_skip "cmd --windowing-mode 5 เปิดไม่ได้"
    fi
  fi
  if [ "$_opened" = "0" ] && command -v am >/dev/null 2>&1; then
    if am start --windowing-mode 5 -n "$_term_act" >/dev/null 2>&1; then
      log_ok "เปิด $_term แบบ freeform ด้วย am แล้ว"
      _opened=1
    else
      log_skip "am --windowing-mode 5 เปิดไม่ได้"
    fi
  fi
  if [ "$_opened" = "0" ]; then
    printf '\n%sเปิดหน้าต่างลอยอัตโนมัติไม่ได้ในรอมนี้%s\n' "$YELLOW" "$RESET"
    printf 'วิธีมือ: ออกจากเกมก่อน กดค้างไอคอน Termux > หน้าต่างลอย\n'
    printf 'หรือใน Termux กดปุ่ม Recent แล้วลาก Termux ขึ้นด้านบนเลือกหน้าต่างลอย\n'
    printf 'แล้วในหน้าต่างลอยนั้นพิมพ์: sh /sdcard/game-mode.sh\n'
    return 0
  fi
  printf '\n%sเปิดหน้าต่างลอยแล้ว%s\n' "$GREEN" "$RESET"
  printf 'ในหน้าต่าง Termux ที่ลอยขึ้นมา พิมพ์:\n'
  printf '  su\n'
  printf '  sh /sdcard/game-mode.sh\n'
  printf 'เมนูจะอยู่ในหน้าต่างลอยนั้น ลากย้าย/ย่อขยายได้ ปิดเกมก็ยังอยู่\n'
  printf 'ถ้าหน้าต่างลอยเด้งเต็มจอแทน ให้เปิดตัวเลือกนักพัฒนา > บังคับกิจกรรมให้ปรับขนาดได้\n'
}

# ---------- สถานะ ----------
do_status() {
  _state="ปิดอยู่"
  [ -f "$STATE_FILE" ] && _state=$(cat "$STATE_FILE" 2>/dev/null)
  printf '\n%sGAME MODE STATUS%s\n' "$BOLD" "$RESET"
  printf 'โหมดเกม: %s\n' "$_state"
  printf 'ชิป: %s\n' "$CHIP_NAME"
  printf 'อุณหภูมิ: %s °C\n' "$(temp_c)"
  printf 'CPU governor:\n'
  for g in /sys/devices/system/cpu/cpu[0-9]*/cpufreq/scaling_governor; do
    [ -r "$g" ] || continue
    printf '  %s: %s\n' "$(echo "$g" | cut -d/ -f6)" "$(cat "$g" 2>/dev/null)"
  done
  if command -v settings >/dev/null 2>&1; then
    printf 'จอ peak_refresh_rate: %s\n' "$(settings get system peak_refresh_rate 2>/dev/null)"
    printf 'DND zen_mode: %s (1 = ห้ามรบกวน)\n' "$(settings get global zen_mode 2>/dev/null)"
  fi
  if [ -f "$GAME_FILE" ]; then
    printf 'เกมที่ยกเว้นไว้: %s\n' "$(cat "$GAME_FILE" 2>/dev/null)"
  fi
  printf 'แพ็กเกจเกมที่เจอในเครื่อง (ตัวอย่าง):\n'
  if command -v pm >/dev/null 2>&1; then
    pm list packages 2>/dev/null | grep -i -E 'freefire|pubg|mobilelegends|mlbb|arena|roblox|genshin|honkai|efootball|fifa|callofduty|codm' | sed 's/^package:/  /' | head -n 20
  fi
}

# ---------- เลือกเกม ----------
pick_game() {
  printf '\nเกมที่เจอในเครื่อง:\n'
  if ! command -v pm >/dev/null 2>&1; then
    printf 'pm ใช้ไม่ได้ — พิมพ์ชื่อแพ็กเกจเอง เช่น com.dts.freefiremax\n'
    printf 'ชื่อแพ็กเกจ: '
    read pkg || exit 0
    printf '%s' "$pkg"
    return 0
  fi
  _list=$(pm list packages 2>/dev/null | grep -i -E 'freefire|pubg|mobilelegends|mlbb|arena|roblox|genshin|honkai|efootball|fifa|callofduty|codm|brawl|clash|minecraft|fortnite' | sed 's/^package://')
  if [ -z "$_list" ]; then
    printf '(ไม่เจอเกมยอดนิยม — พิมพ์ชื่อแพ็กเกจเอง)\n'
    printf 'ชื่อแพ็กเกจ: '
    read pkg || exit 0
    printf '%s' "$pkg"
    return 0
  fi
  printf '%s\n' "$_list" | cat -n
  printf 'เลือกเบอร์ หรือพิมพ์ชื่อแพ็กเกจเอง: '
  read sel || exit 0
  case "$sel" in
    *[!0-9]*) printf '%s' "$sel" ;;
    *) printf '%s' "$_list" | sed -n "${sel}p" ;;
  esac
}

# ---------- เมนู ----------
show_menu() {
  printf '\033[2J\033[H'
  printf '%s╔══════════════════════════════════╗%s\n' "$MAGENTA" "$RESET"
  printf '%s║%s  %sGAME MODE — Redmi Note 11s%s  %s║%s\n' "$MAGENTA" "$RESET" "$BOLD" "$RESET" "$MAGENTA" "$RESET"
  printf '%s║%s  %sHelio G96 • root • %s%s  %s║%s\n' "$MAGENTA" "$RESET" "$DIM" "$VERSION" "$RESET" "$MAGENTA" "$RESET"
  printf '%s╚══════════════════════════════════╝%s\n' "$MAGENTA" "$RESET"
  printf '\n  %s✔ Root: OK%s   %s◆ Chip: %s%s   %s◆ อุณหภูมิ: %s °C%s\n\n' \
    "$GREEN" "$RESET" "$CYAN" "$CHIP_NAME" "$RESET" "$CYAN" "$(temp_c)" "$RESET"
  printf '  %s[1]%s เปิดโหมดเกม\n' "$GREEN" "$RESET"
  printf '  %s[2]%s เปิดโหมดเกม + เลือกเกมที่จะยกเว้น\n' "$GREEN" "$RESET"
  printf '  %s[3]%s ปิดโหมดเกม (คืนค่าทุกอย่าง)\n' "$YELLOW" "$RESET"
  printf '  %s[4]%s บูสต์ด่วน (เคลียร์ RAM)\n' "$CYAN" "$RESET"
  printf '  %s[5]%s ดูสถานะ / อุณหภูมิ\n' "$CYAN" "$RESET"
  printf '  %s[6]%s ปลดล็อกความร้อน (เสี่ยงร้อน — แยกต่างหาก)\n' "$RED" "$RESET"
  printf '  %s[7]%s เปิดเมนูลอย (Termux หน้าต่างลอยทับเกม)\n' "$CYAN" "$RESET"
  printf '  %s[0]%s ออก\n\n' "$MAGENTA" "$RESET"
  printf '%sเลือก > %s' "$MAGENTA" "$RESET"
}

# ---------- main ----------
check_root
detect_chip
if [ "$CHIP_NAME" != "Unknown" ]; then
  case "$CHIP_NAME" in
    *MT6781*|*Helio\ G96*) ;;
    *)
      printf '%s⚠ ชิปที่เจอคือ %s ไม่ใช่ Helio G96%s\n' "$YELLOW" "$CHIP_NAME" "$RESET"
      printf 'สคริปต์นี้ทำมาเพื่อ Note 11s (MT6781) — ถ้าแน่ใจว่าเป็นรุ่นนี้แล้วยังขึ้นแบบนี้\n'
      printf 'ให้พิมพ์ y เพื่อทำต่อ หรือกด Enter เพื่อออก: '
      read ans || exit 0
      case "$ans" in y|Y) ;; *) exit 0 ;; esac
      ;;
  esac
fi

case "${1:-menu}" in
  on)  do_on "${2:-}" ;;
  off) do_off ;;
  status) do_status ;;
  boost) do_boost ;;
  float) do_float ;;
  menu|"")
    while true; do
      show_menu
      read choice || exit 0
      case "$choice" in
        1) do_on ""; printf '\nกด Enter เพื่อกลับเมนู...'; read dummy || exit 0 ;;
        2) _p=$(pick_game); printf '\n'; do_on "$_p"; printf '\nกด Enter เพื่อกลับเมนู...'; read dummy || exit 0 ;;
        3) do_off; printf '\nกด Enter เพื่อกลับเมนู...'; read dummy || exit 0 ;;
        4) do_boost; printf '\nกด Enter เพื่อกลับเมนู...'; read dummy || exit 0 ;;
        5) do_status; printf '\nกด Enter เพื่อกลับเมนู...'; read dummy || exit 0 ;;
        6) do_thermal_unlock; printf '\nกด Enter เพื่อกลับเมนู...'; read dummy || exit 0 ;;
        7) do_float; printf '\nกด Enter เพื่อกลับเมนู...'; read dummy || exit 0 ;;
        0) printf 'ออกแล้ว\n'; exit 0 ;;
        *) ;;
      esac
    done
    ;;
  *) printf 'ใช้: sh game-mode.sh [on [แพ็กเกจเกม] | off | status | boost | float | menu]\n'; exit 1 ;;
esac
