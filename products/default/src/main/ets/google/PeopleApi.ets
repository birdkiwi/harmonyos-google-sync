import { HttpError, send } from '../util/Http';
import { GoogleAuth } from './GoogleAuth';
import { PERSON_FIELDS } from './GoogleMapper';
import { GBatchGetResponse, GListResponse, GPerson, GPersonResponse } from './GoogleTypes';

const BASE: string = 'https://people.googleapis.com/v1/';
/** Only real contacts, not data merged in from public Google profiles. */
const READ: string = `personFields=${PERSON_FIELDS}&sources=READ_SOURCE_TYPE_CONTACT`;
const BATCH_GET_SIZE: number = 50;

export interface FetchedPeople {
  found: Map<string, GPerson>;
  gone: Set<string>;
}

export class PeopleApi {
  private readonly auth: GoogleAuth;

  constructor(auth: GoogleAuth) {
    this.auth = auth;
  }

  async listAll(): Promise<GPerson[]> {
    const all: GPerson[] = [];
    let pageToken: string = '';
    do {
      const page: string = pageToken === '' ? '' : `&pageToken=${encodeURIComponent(pageToken)}`;
      const text: string = await this.call('GET', `people/me/connections?${READ}&pageSize=500${page}`, '', true);
      const response: GListResponse = JSON.parse(text) as GListResponse;
      (response.connections ?? []).forEach((p: GPerson) => {
        all.push(p);
      });
      pageToken = response.nextPageToken ?? '';
    } while (pageToken !== '');
    return all;
  }

  /** Ids in neither result could not be read and must not be acted upon. */
  async fetch(resourceNames: string[]): Promise<FetchedPeople> {
    const result: FetchedPeople = { found: new Map(), gone: new Set() };
    for (let i = 0; i < resourceNames.length; i += BATCH_GET_SIZE) {
      const names: string = resourceNames.slice(i, i + BATCH_GET_SIZE)
        .map((n: string) => `resourceNames=${encodeURIComponent(n)}`).join('&');
      const text: string = await this.call('GET', `people:batchGet?${names}&${READ}`, '', true);
      const response: GBatchGetResponse = JSON.parse(text) as GBatchGetResponse;
      (response.responses ?? []).forEach((r: GPersonResponse) => {
        const requested: string | undefined = r.requestedResourceName;
        if (!requested) {
          return;
        }
        if (r.httpStatusCode === 404 || r.status?.code === 5) {
          result.gone.add(requested);
        } else if (r.person?.resourceName) {
          result.found.set(requested, r.person);
        }
      });
    }
    return result;
  }

  async create(person: GPerson): Promise<GPerson> {
    const text: string = await this.call('POST', `people:createContact?${READ}`, JSON.stringify(person), false);
    return JSON.parse(text) as GPerson;
  }

  /** Fails with 400 if the contact changed since `person.etag` was read. */
  async update(person: GPerson, mask: string): Promise<GPerson> {
    const text: string = await this.call('PATCH',
      `${person.resourceName}:updateContact?updatePersonFields=${mask}&${READ}`, JSON.stringify(person), true);
    return JSON.parse(text) as GPerson;
  }

  async remove(resourceName: string): Promise<void> {
    try {
      await this.call('DELETE', `${resourceName}:deleteContact`, '', true);
    } catch (e) {
      if (!(e instanceof HttpError && e.status === 404)) {
        throw e as Error;
      }
    }
  }

  private async call(method: string, path: string, body: string, idempotent: boolean): Promise<string> {
    const headers: Record<string, string> = {
      'Authorization': `Bearer ${await this.auth.getAccessToken()}`,
      'Content-Type': 'application/json'
    };
    return send(method, BASE + path, headers, body, idempotent);
  }
}
