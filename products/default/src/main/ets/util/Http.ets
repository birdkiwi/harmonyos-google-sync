import { http } from '@kit.NetworkKit';

export class HttpError extends Error {
  readonly status: number;
  readonly body: string;

  constructor(status: number, body: string) {
    super(`HTTP ${status}: ${body.substring(0, 300)}`);
    this.status = status;
    this.body = body;
  }
}

const MAX_ATTEMPTS: number = 5;

function sleep(ms: number): Promise<void> {
  return new Promise<void>((resolve: () => void) => {
    setTimeout(resolve, ms);
  });
}

/**
 * Sends a request and returns the body of a 2xx response. Rate limiting (429)
 * is always retried; 5xx only for `idempotent` requests, because repeating
 * a create could add the same contact twice.
 */
export async function send(method: string, url: string, headers: Record<string, string>, body: string,
  idempotent: boolean): Promise<string> {
  for (let attempt: number = 1; ; attempt++) {
    const client: http.HttpRequest = http.createHttp();
    let status: number = 0;
    let text: string = '';
    try {
      const response: http.HttpResponse = await client.request(url, {
        method: method === 'GET' ? http.RequestMethod.GET : http.RequestMethod.POST,
        customMethod: method === 'PATCH' || method === 'DELETE' ? method : undefined,
        header: headers,
        extraData: body === '' ? undefined : body,
        expectDataType: http.HttpDataType.STRING,
        maxLimit: 50 * 1024 * 1024,
        connectTimeout: 20000,
        readTimeout: 60000,
        usingCache: false
      });
      status = response.responseCode as number;
      text = response.result as string;
    } finally {
      client.destroy();
    }
    if (status >= 200 && status < 300) {
      return text;
    }
    const retry: boolean = status === 429 || (idempotent && status >= 500);
    if (!retry || attempt >= MAX_ATTEMPTS) {
      throw new HttpError(status, text);
    }
    // People API quotas are per minute: 2, 8, 18, 32 s covers a whole window.
    await sleep(2000 * attempt * attempt);
  }
}
