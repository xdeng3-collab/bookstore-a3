#!/usr/bin/env node

/**
 * JWT Token Generator for A2 Testing
 * 
 * This script generates valid JWT tokens for testing the BFF services.
 * It uses HS256 algorithm and creates tokens with the required claims.
 */

const crypto = require('crypto');

// Base64URL encode
function base64urlEncode(str) {
  return Buffer.from(str)
    .toString('base64')
    .replace(/\+/g, '-')
    .replace(/\//g, '_')
    .replace(/=/g, '');
}

// Create JWT token
function createJWT(payload, secret = 'cmu.edu') {
  // Header
  const header = {
    alg: 'HS256',
    typ: 'JWT'
  };

  // Encode header and payload
  const encodedHeader = base64urlEncode(JSON.stringify(header));
  const encodedPayload = base64urlEncode(JSON.stringify(payload));

  // Create signature
  const signatureInput = `${encodedHeader}.${encodedPayload}`;
  const signature = crypto
    .createHmac('sha256', secret)
    .update(signatureInput)
    .digest('base64')
    .replace(/\+/g, '-')
    .replace(/\//g, '_')
    .replace(/=/g, '');

  // Combine all parts
  return `${encodedHeader}.${encodedPayload}.${signature}`;
}

// Parse command line arguments
const args = process.argv.slice(2);
const validUsers = ['starlord', 'gamora', 'drax', 'rocket', 'groot'];

let subject = 'starlord';
let expirationDays = 365;

// Parse arguments
for (let i = 0; i < args.length; i++) {
  if (args[i] === '--user' || args[i] === '-u') {
    subject = args[i + 1];
    i++;
  } else if (args[i] === '--days' || args[i] === '-d') {
    expirationDays = parseInt(args[i + 1]);
    i++;
  } else if (args[i] === '--help' || args[i] === '-h') {
    console.log('JWT Token Generator for A2');
    console.log('');
    console.log('Usage: node generate-jwt.js [options]');
    console.log('');
    console.log('Options:');
    console.log('  -u, --user <username>    Subject (user) for the token');
    console.log('                           Valid values: starlord, gamora, drax, rocket, groot');
    console.log('                           Default: starlord');
    console.log('  -d, --days <days>        Number of days until expiration');
    console.log('                           Default: 365');
    console.log('  -h, --help               Show this help message');
    console.log('');
    console.log('Examples:');
    console.log('  node generate-jwt.js');
    console.log('  node generate-jwt.js --user gamora --days 30');
    console.log('  node generate-jwt.js -u drax -d 7');
    process.exit(0);
  }
}

// Validate user
if (!validUsers.includes(subject)) {
  console.error(`Error: Invalid user "${subject}"`);
  console.error(`Valid users: ${validUsers.join(', ')}`);
  process.exit(1);
}

// Create payload
const now = Math.floor(Date.now() / 1000);
const exp = now + (expirationDays * 24 * 60 * 60);

const payload = {
  sub: subject,
  iss: 'cmu.edu',
  exp: exp,
  iat: now
};

// Generate token
const token = createJWT(payload);

// Output
console.log('JWT Token Generated Successfully');
console.log('================================');
console.log('');
console.log('Subject:', subject);
console.log('Issuer:', payload.iss);
console.log('Issued At:', new Date(payload.iat * 1000).toISOString());
console.log('Expires At:', new Date(payload.exp * 1000).toISOString());
console.log('Valid For:', expirationDays, 'days');
console.log('');
console.log('Token:');
console.log(token);
console.log('');
console.log('Authorization Header:');
console.log(`Bearer ${token}`);
console.log('');
console.log('Test with curl:');
console.log(`curl http://your-alb-dns/status \\`);
console.log(`  -H "X-Client-Type: Web" \\`);
console.log(`  -H "Authorization: Bearer ${token}"`);
console.log('');
console.log('Decode at: https://jwt.io');
