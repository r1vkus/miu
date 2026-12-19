# debug: print UDP datagrams the hook sends (run instead of the app)
import socket, sys
s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); s.bind(("127.0.0.1", 47391)); s.settimeout(float(sys.argv[1]) if len(sys.argv) > 1 else 5)
try:
    while True: print(s.recv(4096).decode("utf-8"), flush=True)
except socket.timeout: pass
