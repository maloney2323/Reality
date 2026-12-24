import {configureIsolatedIndependentOutcomeVerifier} from '../../src/reality-isolated-external-outcome-verifier-host-v1.js';
import {routeExactWorkVerifierWakeRequest} from '../../src/bind-exact-work-verifier-wake-ports.mjs';

export default async function handler(req,res) {
 return routeExactWorkVerifierWakeRequest(req,res,configureIsolatedIndependentOutcomeVerifier);
}
