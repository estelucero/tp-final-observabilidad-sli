import json
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


class AlertReceiver(BaseHTTPRequestHandler):

    def do_POST(self):
        if self.path != "/alerts":
            self.send_error(404)
            return

        try:
            length = int(self.headers.get("Content-Length", 0))

            if not 0 < length <= 1048576:
                self.send_error(400)
                return

            payload = json.loads(self.rfile.read(length))

            notification = {
                "received_at": datetime.now(timezone.utc).isoformat(),
                "status": payload.get("status"),
                "receiver": payload.get("receiver"),
                "alerts": payload.get("alerts", [])
            }

            print(
                json.dumps(notification, ensure_ascii=False),
                flush=True
            )

            self.send_response(200)
            self.end_headers()

        except (ValueError, TypeError):
            self.send_error(400)


if __name__ == "__main__":
    server = ThreadingHTTPServer(
        ("127.0.0.1", 9095),
        AlertReceiver
    )

    print("Webhook disponible en 127.0.0.1:9095", flush=True)

    server.serve_forever()
