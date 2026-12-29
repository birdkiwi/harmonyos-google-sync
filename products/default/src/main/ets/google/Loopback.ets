import { socket } from '@kit.NetworkKit';
import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import { util } from '@kit.ArkTS';
import { RETURN_URI } from '../config/GoogleConfig';
import { tr } from '../util/Strings';

const HOST: string = '127.0.0.1';
/** Gives up on a sign-in nobody finished, so the port is not held forever. */
const TIMEOUT_MS: number = 10 * 60 * 1000;

function escapeHtml(text: string): string {
  return text.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
}

function page(): string {
  return '<!DOCTYPE html><html><head><meta charset="utf-8">' +
    '<meta name="viewport" content="width=device-width, initial-scale=1">' +
    '<style>body{font-family:sans-serif;text-align:center;padding:48px 24px}' +
    'a{display:inline-block;margin-top:24px;padding:12px 24px;border-radius:24px;background:#0A59F7;' +
    'color:#fff;text-decoration:none}</style></head><body>' +
    `<p>${escapeHtml(tr('loopback_done'))}</p>` +
    `<a href="${RETURN_URI}">${escapeHtml(tr('loopback_open_app'))}</a></body></html>`;
}

function response(status: string, body: string): string {
  const length: number = new util.TextEncoder().encodeInto(body).length;
  return `HTTP/1.1 ${status}\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: ${length}\r\n` +
    `Cache-Control: no-store\r\nConnection: close\r\n\r\n${body}`;
}

/**
 * Receives Google's redirect for a Desktop app client, which goes to
 * http://127.0.0.1:<port> instead of the app's own URL scheme. Only one sign-in
 * runs at a time: starting a new one closes the previous listener.
 */
export class LoopbackReceiver {
  private static current?: LoopbackReceiver;
  private readonly server: socket.TCPSocketServer = socket.constructTCPSocketServerInstance();
  private timer: number = -1;
  private suspendId: number = -1;
  private closed: boolean = false;
  /** The sign-in result has been handed on; later requests are only answered. */
  private done: boolean = false;

  /** Starts listening; returns the redirect URI to send to Google. */
  static async start(onRedirect: (uri: string) => void): Promise<string> {
    LoopbackReceiver.current?.close();
    const receiver: LoopbackReceiver = new LoopbackReceiver();
    LoopbackReceiver.current = receiver;
    return receiver.listen(onRedirect);
  }

  private async listen(onRedirect: (uri: string) => void): Promise<string> {
    // Port 0: the system picks a free one.
    await this.server.listen({ address: HOST, port: 0, family: 1 });
    const port: number = (await this.server.getLocalAddress()).port ?? 0;
    const redirect: string = `http://${HOST}:${port}`;
    this.server.on('connect', (client: socket.TCPSocketConnection) => {
      let request: string = '';
      client.on('message', (info: socket.SocketMessageInfo) => {
        request += util.TextDecoder.create('utf-8').decodeToString(new Uint8Array(info.message), { stream: true });
        const end: number = request.indexOf('\r\n');
        if (end < 0) {
          return;
        }
        // "GET /?state=...&code=... HTTP/1.1"
        const target: string = request.substring(0, end).split(' ')[1] ?? '';
        // Anything else, such as /favicon.ico, is turned away and the wait goes on.
        const result: boolean = target.includes('state=') || target.includes('error=');
        const first: boolean = result && !this.done;
        if (first) {
          this.done = true;
          onRedirect(redirect + target);
        }
        client.send({ data: result ? response('200 OK', page()) : response('404 Not Found', '') })
          .catch(() => {
            // The browser left already.
          })
          .finally(() => {
            client.close().catch(() => {
              // Already closed by the browser.
            });
            if (first) {
              this.close();
            }
          });
      });
    });
    this.timer = setTimeout(() => this.close(), TIMEOUT_MS);
    // The browser is in front while the person signs in; ask the system not to suspend the app meanwhile.
    try {
      this.suspendId = backgroundTaskManager.requestSuspendDelay('Google sign-in', () => this.endSuspendDelay())
        .requestId;
    } catch (e) {
      // Not fatal: the redirect is still picked up once the app is back in front.
    }
    return redirect;
  }

  private endSuspendDelay(): void {
    if (this.suspendId >= 0) {
      try {
        backgroundTaskManager.cancelSuspendDelay(this.suspendId);
      } catch (e) {
        // Already ended by the system.
      }
      this.suspendId = -1;
    }
  }

  close(): void {
    if (this.closed) {
      return;
    }
    this.closed = true;
    clearTimeout(this.timer);
    this.endSuspendDelay();
    this.server.off('connect');
    this.server.close().catch(() => {
      // Nothing left to release.
    });
    if (LoopbackReceiver.current === this) {
      LoopbackReceiver.current = undefined;
    }
  }
}
