export const CHAT_BUILD_VERSION = 'reality-chat-build-v1.0';

// Retain the retired server export as an unconditional denial. The existing
// governed build route, not this legacy shim, admits authenticated exact work.
export async function buildFromChat(){
 const error=new Error('CHAT_BUILD_DIRECT_EXECUTION_DISABLED');
 error.status=403;
 throw error;
}
