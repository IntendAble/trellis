# 0006. Protected tasks deferred out of the MVP

- Status: Accepted
- Date: 2026-11-19

## Context

The original brief included "protected tasks": content encrypted with CryptoKit, keys in the Keychain, decryption gated by Touch ID or the device password through LocalAuthentication. Investigation showed:

- Binding the key to device-owner authentication (`SecAccessControl` with `.userPresence`) requires the data-protection keychain, which requires the app to be signed with an Apple team ID. Unsigned or ad-hoc builds and CI cannot use it.
- The weaker alternative (UI-level authentication check plus legacy keychain) does not meet the brief's own bar that protection must not be "merely hidden behind a UI lock".
- Key loss (reinstall, keychain reset, restore to a new Mac) makes data unrecoverable unless a recovery mechanism (recovery code or passphrase) is designed and tested.

The product owner decided on 2026-11-19 to drop the feature from the MVP.

## Decision

No protected-task functionality in the MVP: no LocalAuthentication, CryptoKit or Keychain code. The feature is listed under future possibilities in the roadmap.

## Consequences

- Builds and tests need no Apple team ID.
- Documentation must never imply that Trellis encrypts or locks task content.
- A future design must specify: what is encrypted, key generation and storage, how authentication gates decryption, behavior on authentication failure, missing keys, reinstall and restore, and recovery — and must never silently delete encrypted data or replace a key.
