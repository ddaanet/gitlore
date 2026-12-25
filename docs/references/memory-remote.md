# The memory remote — decisions D8, D64, D65, D80

How the memory submodule's remote is named, created and recorded: the creation
methods and the install-time disclosure, why creating it waits for explicit
confirmation (D8), which url `.gitmodules` records and which the submodule's
remote keeps (D64), and the warning for a private remote under a public parent
(D65), and which urls are refused and how one is shown and compared (D80). Read
it while creating or debugging a memory remote or a clone that cannot reach one.
The install command's own steps are in
[installation.md](installation.md).

- **D8** — remote creation requires explicit user confirmation
- **D64** — the tracked `.gitmodules` records
  `https://github.com/<owner>/<repo>.git` for a GitHub ssh url, given or
  resolved, while the submodule's own remote keeps the url as given, so pushes
  stay on that transport
- **D65** — a confirmed-public parent with a confirmed-private memory or tier
  remote gets one stderr line, because a private repository anywhere in the
  chain aborts an anonymous recursive clone whatever the url form; visibility is
  never changed, and a visibility `gh` cannot read is silent
- **D80** — a url a person hands gitlore, at install or to `gitlore-add-tier`,
  is refused when it carries a secret, before any git call takes it; a url read
  from the user's config is shown without credentials (a plain ssh login kept),
  compared in https form with userinfo dropped, and a remote-chosen url never
  reaches the agent channel; git's captured error text stays off it too, the
  agent getting gitlore's sentence and the file that holds git's

*Rejected:* `gh repo create` as the only remote-creation method · making the
memory push optional in v1 · recording the ssh url in `.gitmodules` · rewriting
the remote to https as well · rewriting an existing install's `.gitmodules` from
`SessionStart` or install · creating tiers public by default · refusing the
mount over visibility · a new flag or command for the visibility check · warning
on an unknown visibility · showing a url as configured · stripping a plain ssh
login · comparing two urls as strings · a url on both channels · cutting the
credential from git's relayed words · keeping a mounted url's credential.

---

## Remote Repository

The memory submodule is pushed to a dedicated remote, matching the parent repo's
provider and visibility where possible.

**Naming**

- Default: `<parent-remote-name>-memory`, derived from `origin` on the parent
  (e.g., `github.com/org/project.git` → `project-memory`).
- If a repo with the default name exists in the target namespace, prompt for an
  alternative.

**Ownership**

- Auto mode creates the repository under the account `gh` is logged in as
  (`gh api user -q .login`), whoever owns the parent `origin`.
- A memory repository under an organisation is created by hand and given to
  install as a url.

**Visibility**

- Default: match parent repo (public parent → public memory; private parent →
  private).
- Rationale: memory is auxiliary to the project; no reason to split access
  control.
- User can override the default.

**Install-time disclosure (informational)**

Before creating the remote, display the proposed name, the owner, and the
visibility inherited from the parent, along with:

> Memory pushed to this remote may contain any context Claude has recorded —
> project details, decisions, or incidental session content. Each memory commit
> is reviewed and confirmed before it's pushed, so you control what goes up.

This is orientation, not a clearance gate. The effective gate is the per-commit
review (FR 11).

**Creation method**

1. **GitHub + `gh` CLI available** →
   `gh repo create <owner>/<name> [--public|--private]` matching parent
   visibility.
2. **Other providers** → emit copy-paste instructions: "Create a repository at
   `<detected-provider>` named `<name>` with matching visibility, then paste the
   clone URL here." Wait for URL.
3. **Parent has no remote** → skip memory remote creation, whether or not `gh`
   is installed. Memory stays local-only. Informational message.

**On creation failure** (auth, quota, network, name collision): fall back to
method 2 (copy-paste). Do not abort install.

**The url `.gitmodules` records (D64, D65)**

The submodule's `remote.origin.url` keeps the url it was wired with — the one
`gh repo view --json sshUrl` returned, or the one the person supplied — so
pushes stay on that transport. The tracked `.gitmodules` records the https form
(`https://github.com/<owner>/<repo>.git`), so a recursive clone, including
Claude Code's `/plugin install`, needs no GitHub SSH key. Only a GitHub ssh url
(`git@github.com:o/r[.git]`, `ssh://git@github.com/o/r[.git]`) is rewritten; an
https url, another host and a local path are recorded as given. A url the person
supplies carries no secret, because install refuses one that does (D80); an
origin added by hand inside memory can, so the url recorded from it has its
userinfo cut (`gitlore_url_without_userinfo … login`, which keeps only a plain
ssh login), and a token never reaches the tracked file.

No script gates on a comparison of `.gitmodules`'s url with the remote's (the
unresolvable-pin report only names a different repo), so the two may differ in
protocol. Every reader of `remote.origin.url` tests only for empty or the
local-only placeholder (`gitlore_is_placeholder_url`); the placeholder is the
one `.gitmodules` value that is matched, by basename, because
`git submodule sync` absolutizes it on the way into `remote.origin.url`. A
`git submodule sync` or a fresh clone sets the submodule's remote to the https
`.gitmodules` url; that is the clone's own remote, and pushing from it needs
https credentials, which an SSH key does not supply and a passing
`gh auth status` does not imply. The push-failure hint, for memory and for each
tier, names the two fixes: `gh auth setup-git`, which registers gh as git's
credential helper, or
`git -C <path> remote set-url origin git@github.com:<owner>/<repo>.git`, which
puts that clone back on SSH and is printed only when the store's origin is a
GitHub https url, with the store's absolute path and the owner and repo read
from that url filled in. Nothing rewrites a clone's remote automatically.
Existing installs keep the url they have. The one rewrite of a recorded
`.gitmodules` url is an install re-run: when origin is a real url and the
recorded one is still the placeholder, `create-remote.sh` writes the https form
of origin and stages it. Nothing else rewrites a `.gitmodules` after the install
that wrote it.

A private repository anywhere in the chain aborts an anonymous recursive clone
whatever the url form. When the person supplies the memory remote (url mode) and
`gh` confirms the parent public and that remote private, install prints one
stderr line naming the remote. Auto mode creates the remote with the parent's
visibility, so it cannot produce the pair while `gh` can read the parent's
visibility; when it cannot (an SSH host alias as the parent origin, no auth for
the org, the network down) the parent reads as private, the memory remote is
created private, and no warning is printed. A visibility `gh` cannot read prints
nothing, and install never changes a repository's visibility.

**Push semantics**

Per NFR5 (double-commit semantics): memory `live` is pushed before parent push
on every `git push`. Parent remote always points at a submodule SHA reachable on
the memory remote.

## The trust boundary (NFR13)

A repository Claude runs in is already trusted, and so is its user's git config:
a credential there (a `pushurl`, an `insteadOf`, a hand-run `remote set-url`) is
theirs, git prints it in every terminal they use, and gitlore does not police
it, only showing such a url cut where it names one. gitlore accepts a url from a
person in two places, install's url mode and `gitlore-add-tier`, and there a url
carrying a secret is refused before git takes it (D80). A url or a tier path
already tracked in the repository, such as a tier's in a `.gitmodules` that
`SessionStart` initializes, is the repository's, trusted with it:
`gitlore_tier_paths` drops a path that reads as climbing out of the store, and
nothing checks further, such as a symlink inside the store.

## Decisions — D8, D64, D65, D80

Why creating the memory remote asks first, and which url the tracked
`.gitmodules` records.

**D8 — Remote creation requires explicit user confirmation**

Creating a remote repository is a visible external action with side effects
outside the local machine (namespace occupancy, provider-side records,
potentially public visibility). Even when `gh` CLI is available and parameters
are straightforward, the agent presents the full proposal — name, owner,
visibility, creation method — and waits for explicit approval before executing.

This confirmation is distinct from the install-time disclosure, which is
informational orientation. D8 gates the specific external action. Rationale:
external actions are not covered by the per-commit review gate and require their
own opt-in.

**D64 — `.gitmodules` records the https url; the remote keeps the one given**

The tracked `.gitmodules` (the parent's for memory, memory's for a tier) records
`https://github.com/<owner>/<repo>.git` for any GitHub ssh url, given or
resolved, so an anonymous recursive clone, including `/plugin install`, needs no
SSH key. The submodule's own `remote.origin.url` keeps the url as given, so
pushes stay on their transport. The mechanism and its residuals are in
[The url `.gitmodules` records](#remote-repository) above. Recording the ssh url
aborts an anonymous clone on a publickey error; rewriting the remote to https as
well breaks existing push auth; rewriting an existing install's `.gitmodules`
from `SessionStart` touches repos that were never asked, so those are fixed
through per-repo briefs only, apart from the placeholder repair an install
re-run makes in the repo it is run in.

**D65 — A private remote under a public parent is warned about, never changed**

A private repository anywhere in the chain aborts an anonymous recursive clone
whatever the url form, so no url choice repairs it. Install in url mode and
`/gitlore:add-tier` print one stderr line when `gh` confirms the parent public
and the memory or tier remote private; visibility is the repository owner's call
and is never changed. An unknown visibility (no `gh`, no auth, non-GitHub, a
local path) is silent, because a warning on a guess is a false alarm every time.
Creating tiers public by default decides the owner's question for them; refusing
the mount strands a legitimate private tier; a flag or command for the check
adds surface for a one-line report.

**D80 — A url handed over with a secret is refused; one from the user's config
is shown without credentials, compared in https form, and never reaches the
agent channel when a remote or a contributor chose it**

A url in the user's config can carry a credential, and a pull request can carry
a url of its own, so a report that names one is a channel for both. Four rules
(`gitlore_url_has_credential`, `gitlore_url_for_display`,
`gitlore_url_without_userinfo` and `gitlore_same_repo_url`, in
`scripts/lib/util-config.sh` and `scripts/lib/resolve-unresolvable-parent.sh`):

- **Refused.** A url a person hands gitlore — the memory url of install's url
  mode (`scripts/install/run.sh`), the `url=` of a `gitlore-add-tier` mount or
  create — is refused when it carries a secret, before any git call takes it and
  before anything is installed or mounted. The secret is what the Shown rule
  cuts: any userinfo in a `scheme://` url other than ssh, and in an ssh url any
  userinfo but a plain login standing alone; a plain login alone is accepted.
  The refusal is one message: it shows the url cut, says to give that url, an
  ssh one with a plain login put back if the host needs one, and says
  authentication comes from a credential helper (`gh auth setup-git` for GitHub)
  or an ssh key. Git prints a url as given, in its errors, in the tier's config
  and in a recorded `.gitmodules`, so a secret it is handed reaches every one of
  them; refusing at the one place gitlore accepts a url closes that, where
  cutting the secret out of git's relayed words leaves an open list of forms and
  relays. A url `gh` resolves never carries one. Someone who relies on a token
  in the url, a CI runner with no helper for instance, cannot mount or install
  that way, and can run `git remote set-url` by hand afterwards.
- **Shown.** In a `scheme://` url other than ssh, all userinfo goes, whatever
  its shape (`user:token@host`, `TOKEN@host`). An ssh url, `ssh://` or the scp
  form, keeps a plain login, made solely of ASCII letters, digits, `.`, `_` and
  `-`, which the reader needs to know which account reaches the host: the
  userinfo up to its first literal `:` is kept alone when it is one (`user:pw@`
  shows `user@`), and otherwise the userinfo goes whole (a percent-encoded
  `user%3Apw@`, which git decodes to the same password in an `ssh://` url and
  passes as written in the scp form). The host follows the authority's last `@`
  in a `scheme://` url; in the scp form it follows the first `@` when the text
  before that `@` is a plain login (`git@host:path@v2` keeps its path), and the
  last `@` otherwise. So of the text before that `@` only a plain login is
  printed, and a password holding `@` leaves nothing of itself printed. A url
  with no userinfo, a local path and an `@` in a path or query print as given.
  The bounds: a login outside the class is treated as a secret too; an scp url
  whose userinfo is not a plain login and whose path holds `@`
  (`alice:pw@host:r@x`) prints mangled, and is refused all the same; and a
  `scheme://` url whose password holds a literal `/` is not seen as carrying
  one, because the authority ends at the first `/`, so it prints as given and is
  not refused.
- **Compared.** Two urls name one repository when both, put through D64's https
  form, lose their userinfo and then a trailing `/` and `.git`; any other pair
  compares as written. `.gitmodules` records https while a module's own remote
  can stay on ssh, so a string comparison reads the same repo as two.
- **Placed.** A url as shown goes to the user only. git's captured error text
  stays off the agent channel because it can carry a hint an agent takes as an
  instruction, typically a lock error's advice to remove the lock file by hand.
  A script run with `CLAUDECODE` set prints gitlore's own sentence about a
  failed git call and then `Git's full output is in <path>.`, naming a new file
  under `${TMPDIR:-/tmp}` that the agent may read for the detail
  (`gitlore_git_output_ref` in `scripts/lib/log.sh`). When the file cannot be
  written, the sentence says git's output could not be saved. With `CLAUDECODE`
  unset, the report carries git's text and no file is written. SessionStart
  writes both channels at once, so it saves the file whatever `CLAUDECODE` says
  (`gitlore_save_git_output`). The file holds git's output with the userinfo
  dropped from every `scheme://` url. The unresolvable-pin report keeps the url
  on the user's line and tells the agent the user has it. Two outputs are
  relayed to whoever ran the command, the agent included: git's stderr that
  gitlore does not capture, and the probe push's output from
  `gitlore-verify-hook`.

## Rejected alternatives

**`gh repo create` as the only remote-creation method.** Locks out non-GitHub
users; the provider-agnostic copy-paste flow covers them.

**Making the memory push optional in v1.** Gitlore without shared memory is a
diminished product. An opt-out can be added later as a preference.

**Showing a url as configured.** A credential in the configured url prints on
whichever channel reads the line (D80).

**Stripping a plain ssh login.** The login names which account reaches the host,
which the reader needs; it is no secret (D80).

**Comparing two urls as strings.** `.gitmodules` records a GitHub repo in https
form while the module's remote stays on ssh, so a string comparison calls one
repo two (D80).

**A url on both channels.** A url a remote or a contributor chose is text the
agent has no use for and the user can read, so the agent's line says the user
has it (D80).

**Cutting the credential from git's relayed words.** Git prints a url in more
forms than the one it was given (a `pushurl`, an `insteadOf` rewrite, a dropped
port, re-encoded userinfo), and its words reach the agent through relays outside
any one helper, so the cut is an open list of forms and call sites; refusing the
url where it is handed over leaves git nothing to print (D80).

**Keeping a mounted url's credential.** The tier's own remote would hold the
token, and git prints it from there in every later fetch and push error (D80).
