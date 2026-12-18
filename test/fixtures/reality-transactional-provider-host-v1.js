// Standalone isolated benchmark service. Run behind an operator-configured
// HTTPS reverse proxy on a separate host, never inside Reality's worker.
// No secrets in the repository; no model, recovery logic, or schedule.
import {readFile,stat} from 'node:fs/promises';
import {resolve,dirname} from 'node:path';
import {createPrivateKey,createPublicKey} from 'node:crypto';
import {createTransactionalProviderFixture} from './reality-transactional-provider-v1.js';
const configPath=process.env.REALITY_FIXTURE_CONFIG_PATH;
if(process.env.REALITY_FIXTURE_ISOLATED!=='true'||!configPath||!configPath.startsWith('/'))
 throw Error('ISOLATED_FIXTURE_EXPLICIT_CONFIGURATION_REQUIRED');
const metadata=await stat(configPath);
if(!metadata.isFile()||(metadata.mode&0o077)!==0)throw Error('FIXTURE_CONFIG_MUST_BE_PRIVATE');
const config=JSON.parse(await readFile(configPath,'utf8'));
const root=dirname(resolve(configPath));
if(typeof config.database_path!=='string'||!config.database_path.startsWith(root+'/')||
 resolve(config.database_path)!==config.database_path||!config.database_path.endsWith('.sqlite')||
 !Array.isArray(config.initial_scopes)||config.initial_scopes.length>12||
 !config.role_credentials||typeof config.role_credentials!=='object'||
 !Number.isInteger(config.port)||config.port<1024||config.port>65535)
 throw Error('EXACT_ISOLATED_FIXTURE_CONFIG_REQUIRED');
const privateKey=createPrivateKey(config.signing_private_key_pem);
const publicKey=createPublicKey(privateKey);
if(publicKey.export({format:'pem',type:'spki'}).trim()!==String(config.pinned_public_key_pem||'').trim())
 throw Error('FIXTURE_PINNED_KEY_MISMATCH');
const faults=config.faults??{};
if(typeof faults!=='object'||Array.isArray(faults)||
 Object.entries(faults).some(([nonce,mode])=>!config.initial_scopes.some(x=>x.attempt_nonce===nonce)||
 !['PRE_COMMIT_DROP','POST_COMMIT_DROP'].includes(mode)))throw Error('INVALID_FAULT_INJECTOR_SCOPE');
// The immutable scenario assignment is not available to the Reality worker.
// Only the initial nonce is faulted. Provider outcome stays in durable SQLite.
const fixture=await createTransactionalProviderFixture({databasePath:config.database_path,
 scopes:config.initial_scopes,roleCredentials:config.role_credentials,
 port:config.port,keyPair:{privateKey,publicKey},injectFault:nonce=>Object.hasOwn(faults,nonce)?faults[nonce]:null});
let closing=false;
async function shutdown(){if(closing)return;closing=true;await fixture.close();}
process.once('SIGTERM',shutdown);process.once('SIGINT',shutdown);
// No credentials, payloads, key or nonce disclosed in process logs.
console.log('ISOLATED_TRANSACTIONAL_PROVIDER_LISTENING');
