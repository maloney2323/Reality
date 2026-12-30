// Existing release trust anchors. No request or environment values enter diagnostics.
const project = 'prj_5A3b0WG9IuvzyEUBw9tD9v8jcha8';
const isolate = 'txqgqqievsttobujcsli';

export function previewAllowed(req) {
  const { VERCEL_ENV: env, VERCEL_PROJECT_ID: id, VERCEL_URL: url,
    REALITY_PERSONAL_CHAT_EXPECTED_PROJECT_REF: ref } = process.env;
  const host = req.headers?.host;
  function deny(reason_code) {
    try {
      console.warn(JSON.stringify({
        reason_code, vercel_env_present: Boolean(env), project_id_present: Boolean(id),
        url_present: Boolean(url), expected_ref_present: Boolean(ref)
      }));
    } catch { /* Logging failure cannot change the denial. */ }
    return false;
  }
  if (!env) return deny('MISSING_VERCEL_ENV');
  if (!id) return deny('MISSING_VERCEL_PROJECT_ID');
  if (!url) return deny('MISSING_VERCEL_URL');
  if (!ref) return deny('MISSING_EXPECTED_PROJECT_REF');
  if (env !== 'preview') return deny('ENV_MISMATCH');
  if (id !== project) return deny('PROJECT_ID_MISMATCH');
  if (ref !== isolate) return deny('PROJECT_REF_MISMATCH');
  if (!host || host !== url) return deny('HOST_MISMATCH');
  return true;
}
