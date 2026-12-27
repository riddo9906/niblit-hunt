"""
Gemini Hunter Controller (gemini.hunter.v2) — Environment-Aware Navigation
for Niblit Hunt AgentUDPBridge.
Reads state on 127.0.0.1:42420 and sends Hunter commands to 127.0.0.1:42421.

Upgrades over v1:
- Stuck detection: tracks displacement over a rolling time window.
- Unstick / obstacle-avoidance maneuver: alternates wall-slide tangent
  steering (+90 / -90 deg), hop/jump, and dodge-roll when stalled.
- Arena re-entry awareness: when outside ARENA_SAFE_RADIUS, steers firmly
  toward ARENA_CENTER (0.0, -32.0) while avoiding getting pinned on props.
- Boss telegraph dodge/parry and stamina-disciplined attack cadence.
"""
import json
import math
import socket
import time

STATE_HOST = "127.0.0.1"
STATE_PORT = 42420
CMD_HOST = "127.0.0.1"
CMD_PORT = 42421

ARENA_CENTER = (0.0, -32.0)  # (x, z)
ARENA_SAFE_RADIUS = 21.0
ARENA_MAX_RADIUS = 22.0

STAMINA_RESERVE = 15.0
DODGE_HEAVY_CD = 1.35
PARRY_CD = 2.0
ATTACK_CD = 0.55
HEAVY_ATK_CD = 2.2
ATTACK_RANGE = 7.5
HEAVY_RANGE = 4.6
PARRY_RANGE = 5.2
HEAL_THRESHOLD = 0.55
HEAL_CD = 4.0
MAX_HEALS = 3

# Environment / navigation tuning
STUCK_WINDOW_SEC = 1.1
STUCK_MIN_DISP = 0.45
UNSTICK_DURATION_SEC = 1.25
JUMP_CD = 1.8


def vec2_len(x: float, z: float) -> float:
    return math.hypot(x, z)


def normalize(x: float, z: float) -> tuple[float, float]:
    l = math.hypot(x, z)
    if l < 1e-5:
        return (0.0, 0.0)
    return (x / l, z / l)


def rotate(x: float, z: float, angle_rad: float) -> tuple[float, float]:
    c = math.cos(angle_rad)
    s = math.sin(angle_rad)
    return (x * c - z * s, x * s + z * c)


def main() -> None:
    recv_sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    recv_sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    recv_sock.bind((STATE_HOST, STATE_PORT))
    recv_sock.settimeout(0.25)

    send_sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)

    last_dodge_t = 0.0
    last_parry_t = 0.0
    last_atk_t = 0.0
    last_heavy_t = 0.0
    last_heal_t = 0.0
    last_jump_t = 0.0
    last_log_t = 0.0
    heals_used = 0
    ticks_seen = 0
    prev_b_atk = ""
    punish_until = 0.0
    light_combo = ["l1", "l2", "l3"]
    heavy_combo = ["h1", "h2"]
    light_idx = 0
    heavy_idx = 0

    # Stuck / obstacle-avoidance state
    anchor_pos: tuple[float, float] | None = None
    anchor_t = 0.0
    unstick_until = 0.0
    unstick_side = 1.0  # alternates +1 (left) and -1 (right)
    unstick_count = 0

    print(
        f"[gemini.hunter.v2] Listening on {STATE_HOST}:{STATE_PORT} -> "
        f"sending to {CMD_HOST}:{CMD_PORT} (env-aware nav enabled)",
        flush=True,
    )

    try:
        while True:
            try:
                data, _ = recv_sock.recvfrom(65535)
            except socket.timeout:
                continue

            try:
                state = json.loads(data.decode("utf-8"))
            except json.JSONDecodeError:
                continue

            ticks_seen += 1
            now = time.monotonic()

            hunter = state.get("hunter", {})
            boss = state.get("boss", {})

            h_pos = hunter.get("pos", [0.0, 0.0, -32.0])
            b_pos = boss.get("pos", [0.0, 0.0, -32.0])
            hx, hz = float(h_pos[0]), float(h_pos[2])
            bx, bz = float(b_pos[0]), float(b_pos[2])

            h_hp = float(hunter.get("hp", 100))
            h_max_hp = max(1.0, float(hunter.get("max_hp", 100)))
            h_stam = float(hunter.get("stamina", 100.0))
            b_atk = str(boss.get("active_attack", "") or "")
            b_hp = float(boss.get("hp", 0))

            # Open a punish window right after a boss attack ends
            if prev_b_atk and not b_atk:
                punish_until = now + 1.8
            prev_b_atk = b_atk

            dx = bx - hx
            dz = bz - hz
            dist = vec2_len(dx, dz)
            dir_x, dir_z = normalize(dx, dz)

            # Arena center pull to stay inside safe radius
            cx = hx - ARENA_CENTER[0]
            cz = hz - ARENA_CENTER[1]
            c_dist = vec2_len(cx, cz)
            in_x, in_z = normalize(-cx, -cz)

            # Base flank vector around boss
            flank_x, flank_z = -dir_z, dir_x

            # Stuck detection: only trigger when we intend to move (far from boss or outside ring)
            want_to_move = (c_dist > ARENA_SAFE_RADIUS) or (dist > 3.2)
            if anchor_pos is None:
                anchor_pos = (hx, hz)
                anchor_t = now
            elif (now - anchor_t) >= STUCK_WINDOW_SEC:
                moved = vec2_len(hx - anchor_pos[0], hz - anchor_pos[1])
                if want_to_move and moved < STUCK_MIN_DISP:
                    unstick_until = now + UNSTICK_DURATION_SEC
                    unstick_side *= -1.0
                    unstick_count += 1
                anchor_pos = (hx, hz)
                anchor_t = now

            nav_mode = "engage"
            if c_dist > ARENA_SAFE_RADIUS:
                # Re-enter arena ring first, with slight tangential bias
                move_x = 0.85 * in_x + 0.15 * flank_x
                move_z = 0.85 * in_z + 0.15 * flank_z
                nav_mode = "reenter"
            elif dist > 5.0:
                move_x = 0.85 * dir_x + 0.30 * flank_x
                move_z = 0.85 * dir_z + 0.30 * flank_z
                nav_mode = "approach"
            elif dist < 2.2:
                move_x = -0.45 * dir_x + 0.75 * flank_x
                move_z = -0.45 * dir_z + 0.75 * flank_z
                nav_mode = "space"
            else:
                move_x = 0.30 * dir_x + 0.85 * flank_x
                move_z = 0.30 * dir_z + 0.85 * flank_z
                nav_mode = "flank"

            move_x, move_z = normalize(move_x, move_z)

            cmd: dict = {
                "move": [round(move_x, 3), round(move_z, 3)],
                "dodge": False,
                "parry": False,
                "heal": False,
                "jump": False,
            }

            # Active obstacle-avoidance / unstick steering
            if now < unstick_until:
                nav_mode = "unstick"
                steer_x, steer_z = rotate(move_x, move_z, unstick_side * math.radians(82.0))
                cmd["move"] = [round(steer_x, 3), round(steer_z, 3)]
                # Hop over low geometry / ledges
                if (now - last_jump_t) >= JUMP_CD:
                    cmd["jump"] = True
                    last_jump_t = now
                # Or side-dodge around corner if still stuck and stamina allows
                elif h_stam >= STAMINA_RESERVE and (now - last_dodge_t) >= DODGE_HEAVY_CD:
                    cmd["dodge"] = True
                    cmd["dodge_dir"] = [round(steer_x, 3), round(steer_z, 3)]
                    last_dodge_t = now

            # Heal logic with potion guard
            if (
                nav_mode != "unstick"
                and h_hp / h_max_hp < HEAL_THRESHOLD
                and heals_used < MAX_HEALS
                and (now - last_heal_t) >= HEAL_CD
                and dist > 3.5
            ):
                cmd["heal"] = True
                heals_used += 1
                last_heal_t = now
            # Defensive parry or dodge on boss attack telegraph
            elif b_atk and dist < 6.0:
                if (
                    dist <= PARRY_RANGE
                    and h_stam >= 20.0
                    and (now - last_parry_t) >= PARRY_CD
                ):
                    cmd["parry"] = True
                    last_parry_t = now
                    punish_until = now + 1.5
                elif (now - last_dodge_t) >= DODGE_HEAVY_CD:
                    cmd["dodge"] = True
                    cmd["dodge_dir"] = [round(flank_x, 3), round(flank_z, 3)]
                    last_dodge_t = now
            # Punish window heavy combo (h1 -> h2)
            elif (
                b_hp > 0
                and now < punish_until
                and dist <= HEAVY_RANGE
                and h_stam >= 30.0
                and (now - last_heavy_t) >= HEAVY_ATK_CD
                and (now - last_atk_t) >= ATTACK_CD
            ):
                cmd["attack_id"] = heavy_combo[heavy_idx % len(heavy_combo)]
                heavy_idx += 1
                last_heavy_t = now
                last_atk_t = now
            # Offensive light combo (l1 -> l2 -> l3) while keeping stamina reserve
            elif (
                b_hp > 0
                and dist <= ATTACK_RANGE
                and h_stam >= STAMINA_RESERVE
                and (now - last_atk_t) >= ATTACK_CD
            ):
                cmd["attack_id"] = light_combo[light_idx % len(light_combo)]
                light_idx += 1
                last_atk_t = now

            payload = json.dumps(cmd).encode("utf-8")
            send_sock.sendto(payload, (CMD_HOST, CMD_PORT))

            if now - last_log_t >= 2.0:
                action = (
                    cmd.get("attack_id")
                    or ("parry" if cmd["parry"] else ("dodge" if cmd["dodge"] else ("jump" if cmd["jump"] else ("heal" if cmd["heal"] else "move"))))
                )
                print(
                    f"[tick={state.get('tick', ticks_seen)}] mode={nav_mode} "
                    f"H_hp={h_hp:.0f}/{h_max_hp:.0f} stam={h_stam:.1f} "
                    f"B_hp={b_hp:.0f} dist={dist:.2f}m r={c_dist:.2f}m "
                    f"stuck={unstick_count} b_atk='{b_atk}' cmd={action}",
                    flush=True,
                )
                last_log_t = now
    except KeyboardInterrupt:
        print("[gemini.hunter.v2] Stopped by operator.", flush=True)
    finally:
        recv_sock.close()
        send_sock.close()


if __name__ == "__main__":
    main()
