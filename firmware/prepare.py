#!/usr/bin/env python3
"""Assemble the pinned SDK, the E05 board patch and the FIDS sources in one tree.

The board patch and SDK checks come from the sibling e05-rescue-assistant checkout,
which stays unmodified."""
import argparse
import os
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
REFERENCE = Path(os.environ.get('E05_REFERENCE', HERE.parent.parent / 'e05-rescue-assistant')) / 'firmware'
sys.dont_write_bytecode = True
sys.path.insert(0, str(REFERENCE))
import prepare_sdk  # noqa: E402

ADV = 'SDK/apps/common/third_party_profile/jieli/rcsp/adv/ble_rcsp_adv.c'
SERVER = 'SDK/apps/common/third_party_profile/jieli/rcsp/ble_rcsp_server.c'
CONFIG = 'SDK/apps/watch/board/br35/sdk_config.h'
USER = 'SDK/apps/watch/user_cfg.c'
BOARD = 'SDK/apps/watch/board/br35/board_ac707n_demo/board_ac707n_demo_cfg.h'
CHARGER = 'SDK/cpu/br35/charge/charge.c'
CHARGER_INIT = 'SDK/cpu/br35/charge/charge_config.c'
BATTERY = 'SDK/apps/watch/battery/battery_level.c'
CHARGING = 'SDK/apps/watch/battery/charge.c'
IDLE = 'SDK/apps/watch/mode/idle/idle.c'

# The board patch in the published DevKit also carries the charging of its own sample. FIDS has a
# different one, below and in src/power.c, so these files go back to the SDK originals.
STOCK = (
    BATTERY, CHARGING, CHARGER, CHARGER_INIT,
    'SDK/cpu/br35/power/power_app.c',
    'SDK/apps/common/ui/lvgl_v8/porting/lv_port_disp.c',
)
# (file, DevKit value, SDK value)
SAMPLE = (
    (CONFIG, '#define TCFG_CHARGE_ENABLE 1 ', '#define TCFG_CHARGE_ENABLE 0 '),
    (BOARD, '("E05-DEV")', '("wallpaper_adv")'),
)

# Charging. The currents, the regulator and the USB reset are those of the original firmware,
# the end voltage is 4.20 V instead of its 4.22 V. src/power.c refuses to compile otherwise.
# (file, old, new)
POWER = (
    (CONFIG, '#define TCFG_CHARGE_ENABLE 0 ', '#define TCFG_CHARGE_ENABLE 1 '),
    (CONFIG, '#define TCFG_RECHARGE_ENABLE 0 ', '#define TCFG_RECHARGE_ENABLE 1 '),
    # The SDK default switches to the DCDC converter. The OEM never does on this board.
    (CONFIG, '#define TCFG_LOWPOWER_POWER_SEL PWR_DCDC15 ', '#define TCFG_LOWPOWER_POWER_SEL PWR_LDO15 '),
    # The USB input resets the chip when a change lasts 2 s. Expect the present state at once,
    # not only after the first event, so that a slow start on USB cannot reset itself.
    (CHARGER_INIT, '    charge_init(&charge_data);\n',
     '    charge_init(&charge_data);\n    charge_check_and_set_pinr(!get_ldo5v_online_hw());\n'),
    # The charger's calibration stays in RAM: no new writes to flash, nothing read from OEM data.
    (CHARGER, '    if (syscfg_read(VM_CHARGE_PROGI_VOLT, &constant_current_progi_volt, 2) != 2) {\n',
     '    static u8 measured;\n    if (!measured) {\n'),
    (CHARGER, 'syscfg_write(VM_CHARGE_PROGI_VOLT, &constant_current_progi_volt, 2);', 'measured = 1;'),
    (CHARGING, '        recharge_timer = 0;\n        charge_start();\n',
     '        recharge_timer = 0;\n        charge_full_flag = 0;\n        charge_start();\n'),
    # The SDK's own charging windows do not exist here.
    (CHARGING, '    case CHARGE_EVENT_CHARGE_START:\n#if TCFG_UI_ENABLE\n', '    case CHARGE_EVENT_CHARGE_START:\n#if 0\n'),
    (CHARGING, '        charge_close_deal();\n\n#if TCFG_UI_ENABLE\n', '        charge_close_deal();\n\n#if 0\n'),
    (CHARGING, '    case CHARGE_EVENT_LDO5V_OFF:\n#if TCFG_UI_ENABLE\n', '    case CHARGE_EVENT_LDO5V_OFF:\n#if 0\n'),
    # Every way off goes through src/power.c. No tones: OEM sound files may still be in flash.
    (BATTERY, '{\n            power_set_soft_poweroff();\n', '{\n            extern void fids_power_off(void);\n            fids_power_off();\n'),
    (BATTERY, '                power_set_soft_poweroff();\n', '                extern void fids_power_off(void);\n                fids_power_off();\n'),
    (BATTERY, '        play_tone_file(get_tone_files()->low_power);\n', ''),
    (CHARGING, '    case LDO5V_OFF_TYPE_LOWPOWER_OFF:\n        power_set_soft_poweroff();\n',
     '    case LDO5V_OFF_TYPE_LOWPOWER_OFF: {\n        extern void fids_power_off(void);\n        fids_power_off();\n    }\n'),
    (IDLE, '    power_set_soft_poweroff();\n', '    extern void fids_power_off(void);\n    fids_power_off();\n'),
    (IDLE, '            int ret = play_tone_file_callback(get_tone_files()->power_off, NULL,\n'
           '                                              app_power_off_tone_cb);\n', '            int ret = -1;\n'),
)


def once(text, old, new):
    if text.count(old) != 1:
        raise SystemExit(f'expected exactly one match in the SDK: {old!r}')
    return text.replace(old, new)


def update(path, data):
    """Write only real changes so an incremental make stays small."""
    if not path.exists() or path.read_bytes() != data:
        path.write_bytes(data)


def drop_sample(sdk, dest):
    """Same starting point for every version of the board patch."""
    root = sdk if (sdk / 'SDK').is_dir() else sdk.parent
    for path in STOCK:
        update(dest / path, (root / path).read_bytes())
    for path, theirs, stock in SAMPLE:
        text = (dest / path).read_text()
        if stock not in text:
            update(dest / path, once(text, theirs, stock).encode())


def overlay(dest):
    app = dest / 'SDK/apps/e05'
    ours = {f.name: f.read_bytes() for f in sorted((HERE / 'src').iterdir()) if f.suffix in ('.c', '.h', '.inc')}
    for old in app.iterdir():
        if old.name not in ours:
            old.unlink()
    for name, data in ours.items():
        update(app / name, data)

    make = dest / 'SDK/build/Makefile.mk'
    lines = [x for x in make.read_text().splitlines(True) if not x.startswith('\tapps/e05/')]
    at = lines.index('c_SRC_FILES := \\\n') + 1
    lines[at:at] = [f'\tapps/e05/{n} \\\n' for n in ours if n.endswith('.c')]
    update(make, ''.join(lines).encode())

    adv = dest / ADV
    text = adv.read_text()
    if 'fids_adv_data' not in text:
        for kind, data in (('adv', 'adv_data'), ('rsp', 'scan_rsp_data')):
            head = f'int rcsp_make_set_{kind}_data(void)\n{{\n'
            text = once(text, head, head +
                        f'    if (1) {{ /* FIDS name and service instead of the vendor payload */\n'
                        f'        extern int fids_{kind}_data(u8 out[31]);\n'
                        f'        {data}_len = fids_{kind}_data({data});\n'
                        f'        app_ble_{kind}_data_set(rcsp_server_ble_hdl, {data}, {data}_len);\n'
                        f'        app_ble_{kind}_data_set(rcsp_server_ble_hdl1, {data}, {data}_len);\n'
                        f'        return 0;\n    }}\n')
        update(adv, text.encode())

    # One name everywhere: the SDK sample name would replace ours in the host's cache after connecting.
    for path, old, new in (
            (USER, 'return (const char *)(bt_cfg.edr_name);', 'extern const char *fids_name(void);\n    return fids_name();'),
            (BOARD, '("wallpaper_adv")', '("FIDS")'),
            # src/fuel.c computes the percentage. The SDK's own must not be written to flash every 5%.
            (BATTERY, 'void bat_info_storage_task_sync()\n{\n', 'void bat_info_storage_task_sync()\n{\n    if (1) return;\n'),
            (SERVER, '    if (e05_is_ccc(att_handle)) return e05_att_read(',
             '    extern uint16_t fids_read_name(uint16_t, uint8_t *, uint16_t);\n'
             '    if (att_handle == 0x0003) return fids_read_name(offset, buffer, buffer_size);\n'
             '    if (e05_is_ccc(att_handle)) return e05_att_read(')):
        text = (dest / path).read_text()
        if new not in text:
            update(dest / path, once(text, old, new).encode())

    done = dest / 'power-patch'
    if not done.exists():
        texts = {path: (dest / path).read_text() for path, _, _ in POWER}
        for path, old, new in POWER:
            texts[path] = once(texts[path], old, new)
        for path, text in texts.items():
            update(dest / path, text.encode())
        done.write_text('applied\n')

    # The board file asks for 5 of 0..9, which reads about -75 dBm next to the host. 9 is the SDK default.
    config = dest / CONFIG
    text = config.read_text()
    if '#define TCFG_BT_BLE_TX_POWER 5 ' in text:
        update(config, once(text, '#define TCFG_BT_BLE_TX_POWER 5 ', '#define TCFG_BT_BLE_TX_POWER 9 ').encode())


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('sdk', type=Path)
    p.add_argument('dest', type=Path)
    a = p.parse_args()
    a.dest.mkdir(parents=True, exist_ok=True)
    if not (a.dest / 'SDK/apps/e05').is_dir():
        prepare_sdk.prepare(a.sdk.resolve(), a.dest.resolve())
        drop_sample(a.sdk.resolve(), a.dest.resolve())
    overlay(a.dest.resolve())
