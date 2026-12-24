#!/usr/bin/env node
// Hanna Property — license key banata hai. Aam taur par GitHub > Actions > "License key" isay chalata hai.
// Private key sirf env HANNA_LICENSE_PRIVATE_KEY se aati hai (repo secret) — file mein ya repo mein kabhi nahi.
//   node hanna_license.js --device HF-XXXX-XXXX --agency "Al Madina Estate" --plan yearly --amount 1
// Koi npm package nahi chahiye.
'use strict';
const crypto = require('crypto');
const fs = require('fs');
const path = require('path');

const arg = (n, d = '') => {
  const i = process.argv.indexOf('--' + n);
  return i < 0 || process.argv[i + 1] === undefined ? d : process.argv[i + 1];
};
const die = (m) => {
  console.error((process.env.GITHUB_ACTIONS ? '::error::' : 'ERROR: ') + m);
  process.exit(1);
};
const url = (b) => Buffer.from(b).toString('base64url');
const ymd = (d) => d.toISOString().slice(0, 10);

const raw = Buffer.from((process.env.HANNA_LICENSE_PRIVATE_KEY || '').trim(), 'base64');
if (!raw.length) die('Secret HANNA_LICENSE_PRIVATE_KEY nahi mila (Settings > Secrets and variables > Actions).');
if (raw.length !== 32) die('HANNA_LICENSE_PRIVATE_KEY theek nahi — Keys file se dobara copy karein.');
const key = crypto.createPrivateKey({
  key: Buffer.concat([Buffer.from('302e020100300506032b657004220420', 'hex'), raw]), format: 'der', type: 'pkcs8',
});

// Kisi doosri Hanna app ki key lag gayi ho to yahin pakri jaye, customer ke phone par nahi.
const pub = crypto.createPublicKey(key).export({ format: 'der', type: 'spki' }).subarray(12).toString('base64');
const dart = fs.readFileSync(path.join(__dirname, '../../lib/services/license_service.dart'), 'utf8');
if ((dart.match(/publicKeyB64 = '([^']*)'/) || [])[1] !== pub) die('Ye private key Hanna Property ki nahi (doosri app ki lagti hai).');

const id = arg('device').toUpperCase().replace(/[^A-Z0-9]/g, '');
if (!/^HF[A-Z0-9]{8}$/.test(id)) die('Device ID aisi honi chahiye: HF-XXXX-XXXX');
const dev = `HF-${id.slice(2, 6)}-${id.slice(6)}`;

let plan = arg('plan', 'yearly');
const amount = Number(arg('amount', '1') || '1');
if (!Number.isInteger(amount) || amount < 1 || amount > 3650) die('Amount sirf number (jaise 1)');
const now = new Date();
const y = now.getUTCFullYear(), m = now.getUTCMonth(), d = now.getUTCDate();
let exp;
if (plan === 'lifetime') {
  exp = '9999-12-31';
} else if (plan === 'days') {
  exp = ymd(new Date(Date.UTC(y, m, d + amount - 1)));
} else if (plan === 'monthly' || plan === 'yearly') {
  const n = plan === 'yearly' ? amount * 12 : amount;
  const last = new Date(Date.UTC(y, m + n + 1, 0)).getUTCDate();
  exp = ymd(new Date(Date.UTC(y, m + n, Math.min(d, last) - 1)));
  if (n === 3) plan = 'quarterly';
  if (n === 6) plan = 'half_yearly';
} else {
  die('Plan ghalat: ' + plan);
}

const payload = Buffer.from(JSON.stringify({ v: 1, app: 'hanna_property', dev, gym: arg('agency').trim(), plan, exp, iss: ymd(now) }));
console.log('Device : ' + dev);
console.log('Expiry : ' + (plan === 'lifetime' ? 'LIFETIME' : exp));
console.log(`HF1.${url(payload)}.${url(crypto.sign(null, payload, key))}`);
