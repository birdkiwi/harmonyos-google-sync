import { asset } from '@kit.AssetStoreKit';
import { common } from '@kit.AbilityKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { url, util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import {
  BUILT_IN_CLIENT, CALENDAR_SCOPE, CLIENT_ID_SUFFIX, clientPrefix, CONTACTS_SCOPE, isConfigured, OAuthClient, REDIRECT_URI
} from '../config/GoogleConfig';
import { SyncStore } from '../store/SyncStore';
import { HttpError, send } from '../util/Http';
import { tr } from '../util/Strings';
import { LoopbackReceiver } from './Loopback';

const AUTH_URL: string = 'https://accounts.google.com/o/oauth2/v2/auth';
const TOKEN_URL: string = 'https://oauth2.googleapis.com/token';
const REVOKE_URL: string = 'https://oauth2.googleapis.com/revoke';
const TOKEN_ALIAS: string = 'google_refresh_token';
/** Advanced settings: the person's own Desktop app client, used instead of the built-in one. */
const CUSTOM_CLIENT_PREFIX: string = 'customClientPrefix';
const CUSTOM_CLIENT_SECRET: string = 'customClientSecret';
/** Redirect URI of the sign-in in progress: the token request must repeat it exactly. */
const PENDING_REDIRECT: string = 'redirect';
/** Where Google's redirect is handed to the page (see DefaultAbility and Index). */
export const KEY_OAUTH_REDIRECT: string = 'oauthRedirect';

interface TokenResponse {
  access_token: string;
  expires_in: number;
  refresh_token?: string;
  id_token?: string;
  scope?: string;
}

interface IdToken {
  sub: string;
  email?: string;
}

export class SignInRequiredError extends Error {
}

function bytes(text: string): Uint8Array {
  return new util.TextEncoder().encodeInto(text);
}

function base64Url(data: Uint8Array): string {
  return new util.Base64Helper().encodeToStringSync(data, util.Type.BASIC_URL_SAFE).replace(/=+$/, '');
}

function randomToken(): string {
  return base64Url(cryptoFramework.createRandom().generateRandomSync(32).data);
}

function sha256(text: string): Uint8Array {
  const md: cryptoFramework.Md = cryptoFramework.createMd('SHA256');
  md.updateSync({ data: bytes(text) });
  return md.digestSync().data;
}

function form(params: Record<string, string>): string {
  return Object.keys(params).map((k: string) => `${k}=${encodeURIComponent(params[k])}`).join('&');
}

/**
 * OAuth 2.0 authorization code flow with PKCE in the system browser. Google
 * rejects sign-in from embedded web views, so ArkWeb is not an option here.
 */
export class GoogleAuth {
  private readonly store: SyncStore;
  private accessToken: string = '';
  private expiresAt: number = 0;

  constructor(store: SyncStore) {
    this.store = store;
  }

  isSignedIn(): boolean {
    return this.readRefreshToken() !== '';
  }

  email(): string {
    return this.store.get('email');
  }

  /** Google lets people untick individual permissions on the consent screen. */
  hasScope(scope: string): boolean {
    if (!this.isSignedIn()) {
      return false;
    }
    // Sign-ins from before calendar support only ever asked for contacts.
    const granted: string = this.store.get('scopes') || CONTACTS_SCOPE;
    return granted.split(' ').includes(scope);
  }

  /** The client from Advanced settings, or the built-in one when none is set. */
  client(): OAuthClient {
    const prefix: string = this.store.get(CUSTOM_CLIENT_PREFIX);
    return prefix === '' ? BUILT_IN_CLIENT :
      { id: prefix + CLIENT_ID_SUFFIX, secret: this.store.get(CUSTOM_CLIENT_SECRET), custom: true };
  }

  customClientPrefix(): string {
    return this.store.get(CUSTOM_CLIENT_PREFIX);
  }

  customClientSecret(): string {
    return this.store.get(CUSTOM_CLIENT_SECRET);
  }

  /**
   * Empty id: back to the built-in client. Refresh tokens belong to the client
   * that issued them, so this is only allowed while signed out.
   */
  setCustomClient(id: string, secret: string): void {
    if (this.isSignedIn()) {
      throw new Error(tr('custom_client_signed_in'));
    }
    if (id.trim() === '') {
      this.store.set(CUSTOM_CLIENT_PREFIX, '');
      this.store.set(CUSTOM_CLIENT_SECRET, '');
      return;
    }
    const prefix: string = clientPrefix(id);
    if (prefix === '') {
      throw new Error(tr('error_invalid_client'));
    }
    if (secret.trim() === '') {
      throw new Error(tr('error_secret_required'));
    }
    this.store.set(CUSTOM_CLIENT_PREFIX, prefix);
    this.store.set(CUSTOM_CLIENT_SECRET, secret.trim());
  }

  canSignIn(): boolean {
    return this.client().custom || isConfigured();
  }

  async startSignIn(context: common.UIAbilityContext): Promise<void> {
    if (!this.canSignIn()) {
      throw new Error(tr('error_not_configured'));
    }
    const client: OAuthClient = this.client();
    const verifier: string = randomToken();
    const state: string = randomToken();
    // Desktop app clients cannot return to the app's scheme, only to a loopback address.
    const redirect: string = client.custom ?
      await LoopbackReceiver.start((uri: string) => AppStorage.setOrCreate<string>(KEY_OAUTH_REDIRECT, uri)) :
      REDIRECT_URI;
    // Stored, because the app may be killed while the browser is in front.
    this.store.set('pkce', verifier);
    this.store.set('state', state);
    this.store.set(PENDING_REDIRECT, redirect);
    await context.openLink(`${AUTH_URL}?` + form({
      'client_id': client.id,
      'redirect_uri': redirect,
      'response_type': 'code',
      'scope': `openid email ${CONTACTS_SCOPE} ${CALENDAR_SCOPE}`,
      'include_granted_scopes': 'true',
      'code_challenge': base64Url(sha256(verifier)),
      'code_challenge_method': 'S256',
      'state': state,
      'prompt': 'select_account'
    }), { appLinkingOnly: false });
  }

  async finishSignIn(redirect: string): Promise<void> {
    const params: url.URLParams = new url.URLParams(redirect.split('#')[0].split('?')[1] ?? '');
    const state: string = this.store.get('state');
    const verifier: string = this.store.get('pkce');
    if (state === '' || params.get('state') !== state) {
      throw new Error(tr('error_wrong_request'));
    }
    this.store.set('state', '');
    this.store.set('pkce', '');
    const redirectUri: string = this.store.get(PENDING_REDIRECT) || REDIRECT_URI;
    this.store.set(PENDING_REDIRECT, '');
    const code: string | null = params.get('code');
    if (!code) {
      throw new Error(tr('error_sign_in_incomplete', params.get('error') ?? 'no code'));
    }
    const token: TokenResponse = await this.requestToken({
      'code': code,
      'code_verifier': verifier,
      'grant_type': 'authorization_code',
      'redirect_uri': redirectUri
    });
    const scopes: string[] = (token.scope ?? '').split(' ');
    if (!scopes.includes(CONTACTS_SCOPE) && !scopes.includes(CALENDAR_SCOPE)) {
      throw new Error(tr('error_no_access'));
    }
    if (!token.refresh_token || !token.id_token) {
      throw new Error(tr('error_no_tokens'));
    }
    // Came straight from Google over TLS, so the signature needs no check.
    const payload: Uint8Array = new util.Base64Helper()
      .decodeSync(token.id_token.split('.')[1], util.Type.BASIC_URL_SAFE);
    const id: IdToken = JSON.parse(util.TextDecoder.create('utf-8').decodeToString(payload)) as IdToken;
    if (this.store.get('account') !== id.sub) {
      this.store.forgetAccount();
    }
    this.writeRefreshToken(token.refresh_token);
    this.store.set('account', id.sub);
    this.store.set('email', id.email ?? '');
    this.store.set('scopes', token.scope ?? '');
    this.remember(token);
  }

  async getAccessToken(): Promise<string> {
    if (this.accessToken !== '' && Date.now() < this.expiresAt) {
      return this.accessToken;
    }
    const refresh: string = this.readRefreshToken();
    if (refresh === '') {
      throw new SignInRequiredError(tr('error_sign_in_first'));
    }
    try {
      this.remember(await this.requestToken({
        'refresh_token': refresh,
        'grant_type': 'refresh_token'
      }));
    } catch (e) {
      if (e instanceof HttpError && e.body.includes('invalid_grant')) {
        this.forget();
        throw new SignInRequiredError(tr('error_expired'));
      }
      throw e as Error;
    }
    return this.accessToken;
  }

  /** Pairings are kept: signing in again with the same account resumes them. */
  async signOut(): Promise<void> {
    const refresh: string = this.readRefreshToken();
    this.forget();
    if (refresh !== '') {
      await send('POST', REVOKE_URL, { 'Content-Type': 'application/x-www-form-urlencoded' },
        form({ 'token': refresh }), true);
    }
  }

  private async requestToken(params: Record<string, string>): Promise<TokenResponse> {
    const client: OAuthClient = this.client();
    params['client_id'] = client.id;
    if (client.secret !== '') {
      params['client_secret'] = client.secret;
    }
    const text: string = await send('POST', TOKEN_URL, { 'Content-Type': 'application/x-www-form-urlencoded' },
      form(params), params['grant_type'] === 'refresh_token');
    return JSON.parse(text) as TokenResponse;
  }

  private remember(token: TokenResponse): void {
    this.accessToken = token.access_token;
    this.expiresAt = Date.now() + (token.expires_in - 60) * 1000;
  }

  private forget(): void {
    this.accessToken = '';
    this.expiresAt = 0;
    const query: asset.AssetMap = new Map();
    query.set(asset.Tag.ALIAS, bytes(TOKEN_ALIAS));
    try {
      asset.removeSync(query);
    } catch (e) {
      if ((e as BusinessError).code !== asset.ErrorCode.NOT_FOUND) {
        throw e as Error;
      }
    }
  }

  private readRefreshToken(): string {
    const query: asset.AssetMap = new Map();
    query.set(asset.Tag.ALIAS, bytes(TOKEN_ALIAS));
    query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
    try {
      const found: asset.AssetMap[] = asset.querySync(query);
      return found.length === 0 ? '' :
        util.TextDecoder.create('utf-8').decodeToString(found[0].get(asset.Tag.SECRET) as Uint8Array);
    } catch (e) {
      if ((e as BusinessError).code === asset.ErrorCode.NOT_FOUND) {
        return '';
      }
      throw e as Error;
    }
  }

  private writeRefreshToken(token: string): void {
    const attributes: asset.AssetMap = new Map();
    attributes.set(asset.Tag.ALIAS, bytes(TOKEN_ALIAS));
    attributes.set(asset.Tag.SECRET, bytes(token));
    attributes.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_FIRST_UNLOCKED);
    attributes.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.OVERWRITE);
    asset.addSync(attributes);
  }
}
