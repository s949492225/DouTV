# tvOS Secondary Verification Feasibility

**Status:** researched for v0.3.2, not shipped as an account-write verification surface.

## Already supported

- Native QR login already handles Douyin's post-scan SMS challenge when the
  passport response contains `error_code = 2046` or
  `account_flow = verify`.
- `DouyinLoginCoordinator` sends and validates the SMS code, carries the issued
  `verify_ticket` back into QR polling, and only marks login complete after the
  authenticated cookies are established.

## Missing surface

The current client does not yet handle the separate Passport identity challenge
used by some write requests:

- A write may return HTTP 200 with an empty body and
  `x-tt-verify-passport-decision`.
- Read endpoints may return `x-vc-bdturing-parameters` with a captcha page.
- The upstream DouDuo client passes the decision value to Douyin's own web
  verification SDK, waits for the user to complete the challenge, and retries
  the same write once.

## Upstream logic worth preserving

1. Never treat the decision header, challenge parameters, SMS code, or returned
   verification ticket as loggable content.
2. Reconcile the write before showing verification. If the comment or action
   already landed, do not ask the user to repeat it.
3. Run the official verification UI in the same browser identity as the
   authenticated session.
4. Retry the original operation exactly once after success, with the same draft
   or action payload.
5. Cancel and failure preserve the draft, do not retry, and return focus to the
   source surface.
6. For reads blocked by a captcha page, open the corresponding official Douyin
   page and retry only after the user completes it.

## tvOS constraint

The installed `AppleTVWebViewKit` private runtime provides the required WebKit
capability, but the upstream verification controller is an iOS touch surface.
The following parts cannot be copied literally:

- Webpack chunk/module identifiers can change whenever Douyin ships a new page.
- Siri Remote cannot provide reliable free drag input for a slider captcha.
- A visible verification surface would participate in tvOS focus, while the
  existing private WebKit fallback is intentionally hidden and read-only.

## Recommended implementation

- Add a visible, focus-isolated official verification overlay only after a
  native write is confirmed not to have landed.
- Prefer QR/original-device or SMS verification options. Offer a phone
  continuation QR for challenges that require pointer-style captcha input.
- Capture the decision header in `URLSession` transport, but never print it.
- Remove the overlay after success, retry once through the existing native
  signed write path, and return focus to the original composer or action.
- Treat SDK-load failure, module-ID drift, navigation, cancellation, and
  timeout as recoverable verification errors with the draft retained.

This is technically feasible only as a sideload experiment because it depends
on private WebKit and Douyin's unstable page internals. It should receive its
own release and real-account verification before replacing the current explicit
"security verification required" failure.
