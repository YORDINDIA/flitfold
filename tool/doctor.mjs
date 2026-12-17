// Read-only App Store Connect preflight. Use the installed Apple team key.
import { createPrivateKey, sign } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { join } from 'node:path';

async function check() {
  const { ASC_KEY_ID: kid, ASC_ISSUER_ID: iss } = process.env;
  if (!/^[A-Z0-9]{10}$/.test(kid) || !iss) throw Error('Set ASC_KEY_ID and ASC_ISSUER_ID.');
  const path = join(homedir(), '.appstoreconnect/private_keys', 'AuthKey_' + kid + '.p8');
  const key = createPrivateKey(readFileSync(path));
  if (key.asymmetricKeyDetails?.namedCurve !== 'prime256v1') throw Error('Expected an Apple EC signing key.');
  console.log('Team key loaded.');
  if (!process.argv.includes('--live')) return;
  const encode = obj => Buffer.from(JSON.stringify(obj)).toString('base64url');
  const iat = Math.floor(Date.now() / 1000);
  const data = encode({alg:'ES256',kid,typ:'JWT'}) + '.' +
    encode({iss,iat,exp:iat+300,aud:'appstoreconnect-v1'});
  const signature = sign('sha256', Buffer.from(data), {key,dsaEncoding:'ieee-p1363'});
  const headers = {Authorization:'Bearer ' + data + '.' + signature.toString('base64url')};
  for (const [resource,field] of [['apps','bundleId'],['bundleIds','identifier']]) {
    const url = new URL('https://api.appstoreconnect.apple.com/v1/' + resource);
    url.searchParams.set('filter[' + field + ']', 'si.yord.flitfold');
    const response = await fetch(url,{headers,redirect:'error',signal:AbortSignal.timeout(20000)});
    if (!response.ok) throw Error('Apple returned HTTP ' + response.status + ' for ' + resource);
    const result = await response.json();
    console.log(resource, result.data.length, result.data.map(item => item.id));
  }
}
check().catch(error => {
  console.error(/^(Set ASC|Expected an Apple|Apple returned)/.test(error.message)
    ? error.message : 'Preflight failed. Check key access and connectivity.');
  process.exitCode = 1;
});
