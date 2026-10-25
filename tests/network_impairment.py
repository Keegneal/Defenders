"""Seeded UDP forwarding for real ENet tests with latency, jitter and packet loss."""
import heapq
import random
import select
import socket
import threading
import time


class ImpairedLink:
    def __init__(self, host_port, latency_ms=90, jitter_ms=25, loss=0.02):
        self.host = ('127.0.0.1', host_port)
        self.socket = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        self.socket.bind(('127.0.0.1', 0))
        self.port = self.socket.getsockname()[1]
        self.latency = latency_ms / 1000
        self.jitter = jitter_ms / 1000
        self.loss = loss
        self.random = random.Random(480)
        self.stopped = threading.Event()
        self.thread = threading.Thread(target=self._run, daemon=True)
        self.thread.start()

    def _run(self):
        client = None
        scheduled = []
        serial = 0
        while not self.stopped.is_set():
            now = time.monotonic()
            while scheduled and scheduled[0][0] <= now:
                _, _, data, target = heapq.heappop(scheduled)
                self.socket.sendto(data, target)
            if not select.select([self.socket], [], [], 0.003)[0]:
                continue
            try:
                data, sender = self.socket.recvfrom(65535)
            except ConnectionResetError:
                continue  # Windows reports ICMP errors after a test peer exits.
            if sender == self.host:
                target = client
            else:
                client = sender
                target = self.host
            if target is None or self.random.random() < self.loss:
                continue
            delay = max(0.0, self.latency + self.random.uniform(-self.jitter, self.jitter))
            serial += 1
            heapq.heappush(scheduled, (time.monotonic() + delay, serial, data, target))

    def close(self):
        self.stopped.set()
        self.thread.join(timeout=2)
        self.socket.close()
