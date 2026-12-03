#!/usr/bin/env python3
"""Minimal Source RCON client for the CI smoke test.

Usage: rcon.py HOST PORT PASSWORD COMMAND [COMMAND ...]
Sends each command in order and prints its response. Exits non-zero if the
connection or authentication fails.
"""
import socket
import struct
import sys

AUTH, EXEC = 3, 2


def send(sock, req_id, kind, body):
    payload = struct.pack('<ii', req_id, kind) + body.encode('utf-8') + b'\x00\x00'
    sock.sendall(struct.pack('<i', len(payload)) + payload)


def recv_exact(sock, n):
    data = b''
    while len(data) < n:
        chunk = sock.recv(n - len(data))
        if not chunk:
            raise ConnectionError('connection closed by server')
        data += chunk
    return data


# Factorio answers each command with a single packet of the full length, even past the 4096 byte
# Source RCON limit (checked with a 20000 character reply), so one recv per command is enough.
def recv(sock):
    (length,) = struct.unpack('<i', recv_exact(sock, 4))
    packet = recv_exact(sock, length)
    req_id, kind = struct.unpack('<ii', packet[:8])
    return req_id, kind, packet[8:-2].decode('utf-8', 'replace')


def main():
    if len(sys.argv) < 5:
        sys.exit(__doc__)
    host, port, password, commands = sys.argv[1], int(sys.argv[2]), sys.argv[3], sys.argv[4:]
    with socket.create_connection((host, port), timeout=30) as sock:
        send(sock, 1, AUTH, password)
        req_id, _, _ = recv(sock)
        if req_id == -1:
            sys.exit('rcon: authentication failed')
        for i, command in enumerate(commands, start=2):
            send(sock, i, EXEC, command)
            _, _, body = recv(sock)
            print('rcon> {}\n{}'.format(command, body).rstrip())


if __name__ == '__main__':
    main()
