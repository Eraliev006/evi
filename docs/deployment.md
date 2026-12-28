# Private Linux deployment

Evi runs as two systemd user services on one machine. PostgreSQL and Ollama run separately. Production binds Auth and Server to IPv4 loopback. Use a trusted HTTPS reverse proxy restricted to the owner's devices. Keep PostgreSQL, Ollama and both Nest ports off the public network. Forward the original Auth and Server paths. The proxy must allow enough time for a 150-second generation.

## Host preparation

Use a dedicated non-root account with a persistent user manager, Node 26, pnpm 11.24.0, Bash, Git, GNU tar, gzip, sha256sum, flock and curl. The systemd user manager must find Node on PATH. Enable lingering for the service account if the services need to survive logout. Install the user unit from a trusted checkout.

```bash
install -d -m 700 ~/.config/evi ~/.config/systemd/user
install -m 644 deploy/evi@.service ~/.config/systemd/user/
systemctl --user daemon-reload
systemctl --user enable evi@auth.service evi@server.service
```

Create two private files, mode 600, using the respective examples in apps/auth and apps/server. Keep the files outside the checkout. Use plain KEY=value lines compatible with Node and systemd.

| File | Settings |
|---|---|
| ~/.config/evi/auth.env | Auth DATABASE_URL and SMTP_HOST, SMTP_PORT, SMTP_USER, SMTP_PASSWORD, SMTP_FROM for implicit TLS |
| ~/.config/evi/server.env | Server DATABASE_URL, PORT=8080, AUTH_URL=http://127.0.0.1:8081, OLLAMA_URL=http://127.0.0.1:11434, OLLAMA_MODEL matching the installed tag |

Use separate databases and accounts. Verify both connection strings before running migrations. Back up both databases and rehearse restoring into separate empty databases. The historical Server migration 20261220171312 removes the original users and login_codes tables. Do not run against an existing installation until the old owner IDs and the restore procedure have been reviewed.

## Delivery

1. Merge the reviewed commit into main. In GitHub Actions run **Evi CI** manually on main. A push or PR only runs checks.
2. After both jobs pass, download the artifact named evi-<commit> from this run. Extract its outer ZIP. Copy the commit and archive SHA-256 from the same trusted run summary.
3. Review migrations against the currently running version. The installer is only suitable for a clean installation or backward-compatible migrations. Stop here if the previous application cannot run against the upgraded schema.
4. On the PC, from a trusted checkout of the release, set COMMIT and SHA256 to the two verified values. Supply the path to the downloaded tarball.

```bash
bash deploy/install.sh /path/to/evi.tar.gz "$COMMIT" "$SHA256" --schema-compatible
systemctl --user status evi@auth evi@server
journalctl --user -u evi@auth -u evi@server --since '10 minutes ago'
```

The package contains runtime sources, configuration templates for the compiler, the lockfile and migrations. Installation needs access to the package registry and includes the TypeScript loader. The installer uses a lock, verifies both identifiers, installs dependencies, typechecks and migrates both databases before switching the current symlink. It restarts both units and checks for a 401 on unauthenticated /auth/session plus the configured default model on /models. A failed restart or readiness check restores the previous symlink and restarts both services. On the first installation failure, the new services stop.

**Rollback is application-only.** Database changes are not reversed. For a later rollback, run the installer with the previously verified artifact and its corresponding SHA and digest only if the current schema is compatible. Keep known-good artifacts outside Actions retention. If migration fails, check both databases before retrying.

## Release checks

- Confirm the expected release directory using `readlink ~/.local/share/evi/current`.
- Perform an actual email login, send a message, open the conversation on the second device and sign out. Check that the old token is rejected. Do not record credentials.
- Reboot the host and check a real generation and the saved history. A successful readiness check alone cannot establish either.
- On a signed-in Mac run `EVI_REQUIRE_KEYCHAIN=1 bash scripts/test-swift.sh`. Check Keychain persistence on signed builds before tagging a release.
