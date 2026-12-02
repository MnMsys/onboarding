# Getting started with `mnm` (sign in with your company account)

About 5 minutes, once. You need three things from DevOps: the `mnm` file for your computer, the
**gateway address** and the **host fingerprint**. Neither the address nor the fingerprint is secret.

## 1. Install `mnm`

| Your computer | File | Put it here |
|---|---|---|
| Linux, or Windows with WSL | `mnm-linux-x86_64` (`mnm-linux-aarch64` on ARM) | `~/.local/bin/mnm` |
| macOS, Apple silicon | `mnm-darwin-arm64` | `~/.local/bin/mnm` |
| macOS, Intel | `mnm-darwin-x86_64` | `~/.local/bin/mnm` |
| Windows | `mnm-windows-x86_64.exe` | a folder on your `PATH`, renamed `mnm.exe` |

On Linux and macOS:

```bash
mkdir -p ~/.local/bin
mv ~/Downloads/mnm-<your file> ~/.local/bin/mnm && chmod +x ~/.local/bin/mnm
xattr -d com.apple.quarantine ~/.local/bin/mnm 2>/dev/null   # macOS only
mnm --version                                                   # 0.2.0 or later
```

If `mnm` is not found, add `export PATH="$HOME/.local/bin:$PATH"` to `~/.bashrc` or `~/.zshrc`
and open a new terminal.

## 2. Add the host

```bash
mnm host add https://<gateway address>:9443 --fingerprint sha256:<fingerprint>
```

It prints `added … = host <name>` and suggests `mnm login`. The fingerprint makes sure you are
talking to the real host: if it says the gateway serves another host, stop and tell DevOps.

## 3. Sign in

```bash
mnm login
```

It prints an address and a code. Open the address in any browser (your phone works too), choose
**Google** or **Microsoft**, sign in with your company account and enter the code. The terminal then
says `signed in as <your email>`.

You stay signed in; the CLI renews it in the background. `mnm logout` signs you out.

## 4. Ask for access

```bash
mnm whoami
```

Send DevOps the line it prints (`<your email> in tenant … (SSO)`) and say what you need to do. Until
DevOps assigns you a role, commands answer `access denied` — that is expected.

## 5. Once DevOps confirms your role

```bash
mnm authz effective          # what you may do
mnm service list             # the services and where they run
mnm use <tenant>/<service>   # the service later commands act on
mnm status                   # services, health, problems
mnm logs -n 50               # the last log lines (-f to follow)
mnm help                     # every command; mnm help <topic> for details
```

## If something goes wrong

| Message | What to do |
|---|---|
| `mnm: command not found` | Step 1: the file is not on your `PATH`, or open a new terminal |
| `… not trusted … --fingerprint` | Run step 2 with `--fingerprint` exactly as DevOps sent it |
| `… not the host … you were given` | Stop: you may not be talking to the real host. Tell DevOps |
| `no SSO for this host` | Run step 2 first; if it persists, the host is not set up for sign-in yet: ask DevOps |
| The browser page says your account is not allowed | Use your company account, not a personal one |
| `access denied: …` (exit 3) | Your role does not include that action; the message names roles that would |
| `your sign-in has expired; run mnm login` | Run `mnm login` again |
