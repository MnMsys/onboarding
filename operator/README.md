# Operator kit: using the `mnm` CLI

`mnm` is how people work with MnMs: see machines and services, read logs, restart, roll out and
roll back. What you may do comes from the **role** DevOps assigns to your name.

## Hosts where people sign in with SSO

If DevOps gave you a gateway address and a fingerprint, follow [SSO-SETUP.md](SSO-SETUP.md) (step by
step, for any OS). In short: put the `mnm` binary for your platform on your PATH (DevOps sends it), then:

```bash
mnm host add https://<gateway>:9443 --fingerprint sha256:<fingerprint>
mnm login        # open the address it prints in any browser, sign in with your company account
mnm whoami
```

Your name in MnMs is your company email; tell DevOps it, so they can assign your role. The sign-in
renews itself; `mnm logout` removes it. DevOps' side: mnms-deploy `docs/runbooks/sso-people.md`.

## Hosts with client certificates

The rest of this page is for hosts without SSO, and for machines, CI and break-glass access, which
keep certificates. Each person signs in with **their own client certificate**, issued by the
host's CA; the control plane's entrance (port 9443) refuses anyone without one, and the API knows
you by the certificate's name.

Setup is once per person, about 10 minutes, in two steps.

## For the operator

You need Linux, macOS (Intel or Apple silicon) or Windows with **WSL** (Ubuntu). On Windows, run
everything below inside WSL: the setup script is bash.

**Step 1: ask for access.** Pick your name (lowercase, e.g. `jane-doe`; it appears in the audit
trail) and run:

```bash
bash mnm-operator.sh request jane-doe
```

It makes your private key in `~/.config/mnm/certs/` (it never leaves your machine) and prints a
certificate request for your tenant (`--tenant <tenant>`; default `scomm`). Send DevOps the request **and the public IP you connect from**
(`curl -s https://ifconfig.me`). Say what you need to do, so they can pick your role.

**Step 2: install.** DevOps sends back a directory (no secrets in it): your certificate, the
host's CA certificate, the gateway address and the `mnm` binary for each platform (the install
picks yours). Then:

```bash
bash mnm-operator.sh install --bundle ./operator-bundle-jane-doe
```

It checks the certificate is yours and valid, installs `mnm` as `~/.local/bin/mnm`, adds the
host (`mnm host add`, whose document is verified against the MnMs root key), selects your tenant,
adds one line to `~/.bashrc` / `~/.zshrc`, and runs `mnm doctor`.

Open a new shell, then:

```bash
mnm whoami
mnm authz effective                 # what you may do
mnm service list
mnm use <tenant>/<service>          # the service later commands act on
mnm status                          # services, health, problems, certificates
mnm container ps
mnm logs -n 50                      # -f to follow live
```

`mnm help` lists every command; `mnm help <topic>` explains context, exit codes, manifests and more.

`bash mnm-operator.sh status` shows your setup and when your certificate expires (30 days by
default). Before it expires, run step 1 again with the same name (your key is kept) and send the
new request.

`mnm host add` through the entrance needs an `mnm` built with mnms-cli `7bb0095` or later
(`host add` with the configured CA and client certificate): older builds fetch the host document without the CA and client certificate
and fail with "error sending request". The bundle's binary has it.

**Not available yet:** `mnm ssh` (the SSH gateway is not deployed). `mnm logs -f` and `mnm shell`
reach the Manager's relay through the same entrance, once the control plane runs an Agent whose
entrance carries the relay (mnms-agent `f7a7f83`, 2026-11-20).

**If something fails:**

| Message | Meaning |
|---|---|
| `mnm doctor` says the API does not answer | your IP is not allowed on the gateway yet: ask DevOps |
| `alert certificate required` / `unknown ca` | `~/.config/mnm/env.sh` not loaded (new shell), or not the certificate from the bundle |
| `certificate has expired` | ask for a new one (step 1 again) |
| `access denied: …` (exit 3) | your role does not include that action; the message names the roles that would and how to get one |
| `Cannot find module` from `mnm` | an old Node.js `mnm-cli` from npm is on your PATH first; open a new shell, or `npm unlink -g mnm-cli` |

## For DevOps

From the build machine, where the Host CA lives (`~/mnms-keys/pki`). First the released `mnm`
for every platform (once per release; needs `gh auth login` or `GH_TOKEN` with read access to
mnms-cli, which is private):

```bash
./fetch-mnm.sh            # latest release -> ./mnm-v<version>/, checked against SHA256SUMS
./issue-operator-cert.sh --csr jane-doe.csr --pki ~/mnms-keys/pki \
    --gateway https://203.0.113.10:9443 --mnm ./mnm-v0.1.0
```

`--mnm` also takes a single Linux x86_64 binary you built yourself (`cargo build --release`).
How releases are cut: mnms-cli README, "Releases".

`--tenant` (default `scomm`) must match the request; `--out` sets the bundle directory. It refuses
a request whose subject is not exactly `CN=<name>,O=<tenant>`, a reserved name
(`platform-admin`, `root`, …) or a bad signature; issues a client-only certificate (30 days,
`--days` up to 90); and writes `operator-bundle-<name>/` with a `SHA256SUMS`. Then, after deciding
what the person may do:

```bash
mnm authz assignment create jane-doe builtin/appops --tenant scomm   # role (see: mnm authz role list)
# on the control plane: their IP on the entrance, then save
iptables -I INPUT 1 -s <ip>/32 -p tcp --dport 9443 -m comment --comment "MnMs entrance 9443: operator jane-doe" -j ACCEPT
netfilter-persistent save
```

Common roles: `builtin/viewer` (read only), `builtin/appops` (see and restart services),
`builtin/tenant-admin`, `builtin/platform-owner` (everything; keep to a few people). Container root
always needs `builtin/container-root` **and** an elevation approved by someone else.

**Offboarding:** `mnm authz assignment revoke <assignment>` (see `mnm authz assignment list`), remove their
firewall rule; the certificate then expires by itself.

The host document `mnm host add` reads is served by the API from `MNMS_API_HOST_DOCUMENT`
(`mnm host document --gateway https://<cp>:9443`, signed with the host key; re-sign it when the
gateway address or the license changes).
