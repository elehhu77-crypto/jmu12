# Secure Store RPC rollout

## Stage 1 deployed
- Added six `edge_*` database wrappers. They can be executed only by `service_role`.
- Added Edge Function `secure-store-rpc` with `verify_jwt=true`.
- The Edge Function verifies the caller with Supabase Auth, derives `p_actor` from the verified user, and invokes only the fixed six-operation allowlist.
- Updated `index.html` so the six client operations use the Edge Function and unwrap its `{ ok, data }` response.

## Important rollout safety
The original six RPCs still retain their old `authenticated` grants during rollout. This is deliberate: already-installed app versions call those RPCs directly. Revoking them before the updated app is published and adopted would break those versions.

After publishing the updated app and allowing clients to update, run `security/FINAL-CUTOVER-AFTER-APP-ROLLOUT.sql`. Then re-check the Supabase security issues; the `authenticated_security_definer_function_executable` finding for the original six RPCs should disappear. Do not revoke the old grants before that release gate.

## Verification performed
- Edge Function deployment confirmed active, version 1, `verify_jwt=true`.
- SQL ACL verification: all six `edge_*` wrappers have `anon_exec=false`, `authenticated_exec=false`, `service_role_exec=true`.
- Transactional wrapper test with a real store owner identity returned the expected `false` result for a non-blocked phone.
- Cross-store test using the owner of store 235 against store 285 was denied as expected; transaction rolled back.
- No customer/order/stock data was intentionally modified by these tests.

## Not yet verified
A full authenticated HTTP end-to-end test from the released mobile app still needs to be performed after the app build is installed. The final revoke/cutover has not been run.
