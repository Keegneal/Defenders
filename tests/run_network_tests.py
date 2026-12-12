"""Run a real host and client; no Steam account needed for this regression test."""
import argparse
import json
import os
from pathlib import Path
import socket
import subprocess
import tempfile
import time
from network_impairment import ImpairedLink

parser = argparse.ArgumentParser()
parser.add_argument('--godot', required=True, help='Path to the Godot 4.6 executable')
parser.add_argument('--lifecycle', action='store_true', help='Test late joins, capacity, host disconnect, and reconnect')
parser.add_argument('--defense', action='store_true', help='Test objective/enemy snapshots, loss, restart, and clear')
parser.add_argument('--jump', action='store_true', help='Test predicted/replicated jumping and held input')
parser.add_argument('--swing', action='store_true', help='Test repeated client swings while moving')
parser.add_argument('--placement', action='store_true', help='Test placement, late join, ownership, damage and restart')
parser.add_argument('--ability', action='store_true', help='Test Warrior presets, Shield Wall, Focus Fire and cooldown replication')
parser.add_argument('--wave', action='store_true', help='Test build timer, 50 beans, wave late join, locks and restart')
parser.add_argument('--run', action='store_true', help='Test five waves, independent card drafts, owner upgrades and restart')
parser.add_argument('--blood', action='store_true', help='Test client sword bleed, ballista bonus and personal Blood Awakenings')
parser.add_argument('--blood-kit', action='store_true', help='Test client Red Harvest, Blood Oath, Blood meter and mote collection')
parser.add_argument('--relics', action='store_true', help='Test a Death host and Blood client: per-player relics and the Exsanguinate reaction')
parser.add_argument('--impaired', action='store_true', help='Add 90 ms each way, 25 ms jitter, and 2%% UDP packet loss')
args = parser.parse_args()
if sum([args.lifecycle, args.defense, args.jump, args.swing, args.placement, args.wave, args.ability, args.run, args.blood, args.blood_kit, args.relics]) > 1:
    parser.error('Choose one test mode')
if args.impaired and args.lifecycle:
    parser.error('Impaired link supports one client')
project = Path(__file__).resolve().parents[1]
with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
    sock.bind(('127.0.0.1', 0))
    port = sock.getsockname()[1]
with tempfile.TemporaryDirectory(prefix='defenders-network-') as folder:
    temp = Path(folder)
    processes = []
    logs = []
    link = ImpairedLink(port) if args.impaired else None
    try:
        roles = ('host', 'client1', 'client2', 'client3', 'overflow') if args.lifecycle else ('host', 'client')
        for role in roles:
            log = (temp / f'{role}.log').open('w', encoding='utf-8')
            logs.append(log)
            command = [args.godot, '--headless', '--max-fps', '60', '--path', str(project),
                       '--script', 'res://tests/relic_party_network_peer.gd' if args.relics else 'res://tests/blood_kit_network_peer.gd' if args.blood_kit else 'res://tests/blood_network_peer.gd' if args.blood else 'res://tests/run_network_peer.gd' if args.run else 'res://tests/warrior_network_peer.gd' if args.ability else 'res://tests/bean_wave_network_peer.gd' if args.wave else 'res://tests/placement_network_peer.gd' if args.placement else 'res://tests/swing_network_peer.gd' if args.swing else 'res://tests/jump_network_peer.gd' if args.jump else 'res://tests/defense_network_peer.gd' if args.defense else 'res://tests/lifecycle_peer.gd' if args.lifecycle else 'res://tests/network_peer.gd', '--', f'--role={role}',
                       f'--port={link.port if link and role != "host" else port}', f'--report={temp / (role + ".json")}']
            processes.append(subprocess.Popen(command, stdout=log, stderr=log,
                             creationflags=subprocess.CREATE_NO_WINDOW if os.name == 'nt' else 0))
            if role == 'host':
                time.sleep(1.5)
            elif args.lifecycle:
                time.sleep(0.8)
        for process in processes:
            try:
                process.wait(timeout=42)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait()
        failures = []
        for role, process in zip(roles, processes):
            result_path = temp / f'{role}.json'
            result = json.loads(result_path.read_text()) if result_path.exists() else {'passed': False, 'error': 'Missing report'}
            text = (temp / f'{role}.log').read_text(encoding='utf-8')
            print(json.dumps(result, indent=2))
            if process.returncode != 0 or not result['passed'] or 'SCRIPT ERROR' in text or '\nERROR:' in text:
                failures.append(role)
                print(text)
        if failures:
            raise SystemExit('Network tests failed: ' + ', '.join(failures))
        print('PASS: Death host and Blood client, per-player relics, Exsanguinate and replicated Blood Thralls' if args.relics else 'PASS: client Red Harvest and Blood Oath, host-owned Blood meter and replicated mote collection' if args.blood_kit else 'PASS: client bleed, ballista exploitation, personal Blood Awakenings and wave cleanup' if args.blood else 'PASS: five waves, personal card drafts, owner-only upgrades, persistence and restart' if args.run else 'PASS: client Shield Wall, host Focus Fire, cooldown and path replication' if args.ability else 'PASS: build countdown, 50 beans, placement locks, late join/rejoin, health, wave clear and restart' if args.wave else 'PASS: placement, late join, client requests, ownership, shot/health replication, and restart cleanup' if args.placement else 'PASS: moving client swings, bounded corrections, animation continuity, and no vertical hopping' if args.swing else 'PASS: predicted jumping, host/client replication, landing, and held-input suppression' if args.jump else 'PASS: objective/enemy snapshots, late join, loss, host restart, and clear' if args.defense else 'PASS: late join, four-player limit, host disconnect, and reconnect' if args.lifecycle else
              'PASS: host/client movement, shared combat, disconnect cleanup, and rehosting')
    finally:
        if link: link.close()
        for process in processes:
            if process.poll() is None:
                process.kill()
                process.wait()
        for log in logs:
            log.close()
