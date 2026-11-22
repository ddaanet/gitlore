# Review of the credential cut at the git relays

- Date: 2026-11-22
- Commits reviewed, both on `dev`:
  - `3a51698d666916508d5e56d1e690340838dd8100`, "merge, push, resolve and
    add-tier relay git's words with the remote's credential cut, authority
    included"
  - `320992f3207049586346a527b737c6f844039a33`, "resolve's merge-state guard
    comment names the probe that runs before it"
- git: 2.47.3. bash: 5.2.37 and a built 3.2.57.

This is a report, not a plan: it proposes no fix and assigns no severity. The
choice between approaches is my human partner's.

## How it was reviewed

Each commit went through `code-review medium <sha>`, and both runs reviewed the
named commit's diff. Every finding the skill returned was checked against real
git and against `gitlore_cut_url_credential` before being relayed, and the
checks the brief asked for were added. Nothing in the checkout was changed.
Probes were throwaway scripts under `/tmp/claude/gitlore-fanout-1122/review/`
that source `scripts/lib/util-config.sh` and call only the helper, plus real
`git ls-remote`, `fetch` and `push` against unresolvable hosts, a local 401
server and an ssh stub. Mutations ran in a `git archive HEAD` copy of `scripts/`
and `tests/`, since removed.

"Verified by running" below means the quoted lines were observed. "Verified by
reading" means no command produced the state.

## Commit 3a51698d

### Finding 1: the url handed to the helper is not always the url git used

- Sites: `scripts/lib/resolve-push.sh:208`, `:289`, `:323`;
  `scripts/lib/resolve-merge-stores.sh:165`;
  `scripts/lib/resolve-unresolvable.sh:171`, `:195`; `scripts/resolve.sh:150`,
  `:216`.
- What goes wrong: each site reads the url with
  `git config --get remote.origin.url`. When `remote.origin.pushurl` or a
  `url.<base>.insteadOf` carries the credential, git uses another url, the
  helper is given one without the credential, and the relay prints git's words
  uncut.
- Verified by running.

Input, pushurl: `remote.origin.url` is `ssh://git@example.invalid/o/r.git`,
`remote.origin.pushurl` is `ssh://bot:s3cret@example.invalid/o/r.git`, then
`git push -q origin HEAD:live` through a stub ssh that refuses with OpenSSH's
shape. Observed, then the helper's output for that text:

```text
config --get: ssh://git@example.invalid/o/r.git
git bot:s3cret@example.invalid: Permission denied (publickey).
cut bot:s3cret@example.invalid: Permission denied (publickey).
```

Input, insteadOf: `remote.origin.url` is `corp:o/r.git`, with
`url.git://TOKEN@nohost.invalid/.insteadOf` set to `corp:`, then
`git fetch -q origin live`:

```text
config --get: corp:o/r.git   get-url: git://TOKEN@nohost.invalid/o/r.git
git fatal: unable to look up TOKEN@nohost.invalid (port 9418) (Name or service not known)
cut fatal: unable to look up TOKEN@nohost.invalid (port 9418) (Name or service not known)
```

### Finding 2: a bare token that git re-encodes is relayed whole

- Site: `scripts/lib/util-config.sh:178-185`.
- What goes wrong: git's password prompt quotes the username percent-encoded by
  its own rule. For a token holding a character git encodes, that string is
  neither the authority as written nor its decoded form, the two the helper
  matches.
- Verified by running, against a local server answering every request 401, with
  `GIT_TERMINAL_PROMPT=0` and an empty `credential.helper`.

Observed (`url` is the input, `git` its stderr, `cut` the helper's output):

```text
url http://a+b@127.0.0.1:34673/o/r.git
git fatal: could not read Password for 'http://a%2Bb@127.0.0.1:34673': terminal prompts disabled
cut fatal: could not read Password for 'http://a%2Bb@127.0.0.1:34673': terminal prompts disabled

url http://a!b@127.0.0.1:34673/o/r.git
git fatal: could not read Password for 'http://a%21b@127.0.0.1:34673': terminal prompts disabled
cut fatal: could not read Password for 'http://a%21b@127.0.0.1:34673': terminal prompts disabled
```

Cut correctly in the same run, each to
`could not read Password for 'http://127.0.0.1:34673'`: `ghp_abc123` (quoted as
written), `tok%2Bx` (quoted as written), `a%21b` (quoted as written), `a%2Db`
(quoted decoded, `a-b`) and `to%6Ben` (quoted decoded, `token`).

### Finding 3: git drops the port or the brackets from the authority it prints

- Site: `scripts/lib/util-config.sh:174-178`.
- What goes wrong: the helper matches the authority with its port and brackets.
  In two forms git prints or hands on the authority without them.
- Verified by running. ssh's wording is a stub's, as in the suite; what git
  hands ssh is observed. The stub ran with `GIT_SSH_VARIANT=ssh`: as a `simple`
  variant git refuses the bracketed urls with
  `fatal: ssh variant 'simple' does not support setting port`.

Observed:

```text
url   git://TOKEN@nohost.invalid:9999/o/r.git
git   fatal: unable to look up TOKEN@nohost.invalid (port 9999) (Name or service not known)
cut   fatal: unable to look up TOKEN@nohost.invalid (port 9999) (Name or service not known)

url   ssh://alice:s3cret@[::1]:2222/o/r.git
git   SSH-ARGV: [-o] [SendEnv=GIT_PROTOCOL] [-p] [2222] [alice:s3cret@::1] [git-upload-pack '/o/r.git']
      alice:s3cret@::1: Permission denied (publickey).
cut   alice:s3cret@::1: Permission denied (publickey).

url   ssh://alice:s3cret@[example.invalid]:2222/o/r.git
git   SSH-ARGV: [-o] [SendEnv=GIT_PROTOCOL] [-p] [2222] [alice:s3cret@example.invalid] [git-upload-pack '/o/r.git']
      alice:s3cret@example.invalid: Permission denied (publickey).
cut   alice:s3cret@example.invalid: Permission denied (publickey).

url   ssh://alice:s3cret@[::1]/o/r.git
git   alice:s3cret@::1: Permission denied (publickey).
cut   alice:s3cret@::1: Permission denied (publickey).
```

### Finding 4: relays of git's words that do not go through the helper

- Sites:
  - `scripts/lib/rewrite-guard.sh:35`, reached from
    `scripts/lib/resolve-merge-prepare.sh:109` and so from `/gitlore:merge` and
    `/gitlore:push`: `git said: $out`, the stderr of the `gitlore/rewrites`
    fetch.
  - `scripts/cross-rewrite.sh:141`, `:156`, `:205`: `git said: $err`.
  - `scripts/record-rewrite.sh:99`, `:154`: the fetch and push errors.
  - `scripts/lib/session-memory.sh:129`, `:172` and
    `scripts/lib/session-tiers.sh:90`, `:127`: `git said:` at session start.
- What goes wrong: `docs/references/memory-remote.md:189-192` says git's words
  relayed after a failed fetch by `/gitlore:merge` and `/gitlore:push` go
  through the helper; the rewrite-guard relay on that path does not.
  `cross-rewrite.sh` is the command the rewrite refusal tells the agent to run.
  The commit deletes the `TODO.md` entry for this channel, and no committed TODO
  file tracks these sites.
- Verified by reading: a grep for the helper finds no call in those files.

### Finding 5: a stray bash line beside the relayed message

- Site: `scripts/lib/util-config.sh:183-184`.
- What goes wrong: a `%` in the authority that two hex digits do not follow
  makes `printf '%b'` complain on stderr at every relay. printf exits 0, so
  nothing aborts under `set -euo pipefail` and the text still comes out.
- Verified by running under bash 5.2.37 and 3.2.57, url
  `https://bob:pa%ss@host.invalid/o/r.git`, with the helper called as
  `resolve.sh:150` calls it and as `resolve-merge-stores.sh:165` does.

```text
/Users/david/code/gitlore/scripts/lib/util-config.sh: line 184: printf: missing hex digit for \x
```

A `%00` in the authority prints, under bash 5.2.37 only:

```text
/Users/david/code/gitlore/scripts/lib/util-config.sh: line 184: warning: command substitution: ignored null byte in input
```

### Finding 6: no test fails when the raw-authority substitution is removed

- Sites: `tests/remote_credential_relay.bats`, `tests/add_tier_urls.bats`,
  against `scripts/lib/util-config.sh:178`.
- What goes wrong: in every fixture the decoded authority equals the raw one, or
  git quotes the decoded form, so line 185 does the cut alone. The case line 178
  exists for, a `%`-bearing token git quotes as written (`tok%2Bx` in finding
  2's run), has no test.
- Verified by running both files in the copy with line 178 replaced by `:`: 10
  of 10 and 15 of 15 pass.

### Refuted from the skill's list

- "Any `ssh://user:pw@host:2222` leaks because git moves the port into `-p`."
  For an unbracketed host git hands ssh the authority whole, and the helper cuts
  it. Verified by running:

  ```text
  url   ssh://alice:s3cret@example.invalid:2222/o/r.git
  git   SSH-ARGV: [-o] [SendEnv=GIT_PROTOCOL] [alice:s3cret@example.invalid:2222] [git-upload-pack '/o/r.git']
        alice:s3cret@example.invalid:2222: Permission denied (publickey).
  cut   alice@example.invalid:2222: Permission denied (publickey).

  url   git://alice:s3cret@nohost.invalid:9999/o/r.git
  git   fatal: unable to look up alice:s3cret@nohost.invalid:9999 (port 9418) (Name or service not known)
  cut   fatal: unable to look up nohost.invalid:9999 (port 9418) (Name or service not known)
  ```

- "The scp form `alice:pw@host:o/r.git` needs an authority cut." git takes
  `alice` as the host and puts the rest in the remote command, so no destination
  carries the password. Verified by running:

  ```text
  url   alice:s3cret@example.invalid:o/r.git
  git   SSH-ARGV: [alice] [git-upload-pack 's3cret@example.invalid:o/r.git']
  ```

### Checked, no finding

- Text holding no credential comes back unchanged, under both bashes, for: an
  empty url; `file:///srv/x`; the local path `/srv/a b/x`;
  `https://github.com/o/r` against git's `Could not resolve host: github.com`;
  the url `https://h/x` against text holding `hosting` and `path/hx`. Verified
  by running.
- The substitutions are literal. A url holding `*`, `?`, `[c]`, `&` or a
  backslash, and text holding spaces, a tab and several lines, are cut where the
  url or authority appears and nowhere else, with identical output under bash
  5.2.37 and 3.2.57. A password holding `@` (`git://u:p@ss@h/p`) and a decoded
  space (`u:p%20w`) are cut. Verified by running.
- Each relay is reached and guarded by a test. A logging probe in the copy
  showed all 13 call sites entered: `add-tier.sh:198`, `:230`;
  `add-tier-seed.sh:55`, `:59`; `resolve-merge-prepare.sh:269`;
  `resolve-merge-stores.sh:165`; `resolve-push.sh:208`, `:289`, `:323`;
  `resolve.sh:150`, `:216`; `resolve-unresolvable.sh:171`, `:195`. Bypassing the
  cut at one site at a time turned red the test that names that relay, for every
  site; some sites also turn red a neighbouring test that passes through them.
  Removing line 185 turned red only the percent-encoded test. Verified by
  running.
- Seen in the grep for network git calls and not probed: three calls whose
  stderr is not captured at all, `scripts/cc-hooks/session-start.sh:173` and
  `scripts/lib/session-tiers.sh:37` (`submodule update --init`, to the hook's
  stderr) and `scripts/install/create-remote.sh:59` (`push -u origin live`).
  `scripts/lib/continuation.sh:229`, named in the deleted TODO entry, pushes to
  `.` and quotes no remote url. Verified by reading.

## Commit 320992f3

No findings in the changed lines. The new comment's two claims hold by reading:
the `ls-remote` probe at `scripts/resolve.sh:147-157` exits before the guard
loop at `:270-272`, and that loop precedes `gitlore_resolve_check_pins` and
every `check_store_gates` call.

The skill raised three items, none in the diff:

- `scripts/resolve.sh:2-3` says the detection order "matches Section 6.2 of the
  spec". A grep for `6.2` over `docs/` and `scripts/` hits only that line, so a
  reader has no section to check. Present before this commit. Verified by
  running the grep.
- The probe ending the run before the purely local stale-merge guard is the
  order `docs/references/merge-and-resolve.md:105-107` states as designed.
  Present before this commit. Verified by reading.
- Its claim that "reported" is wrong for the repair outcome is refuted for the
  paths read: `gitlore_recover_stale_no_merge_head` in
  `scripts/lib/resolve-recovery.sh` emits a message before each `return 0` of
  its own. `gitlore_recover_landed_merge`, which one of those paths calls, was
  not read.

## What the findings have in common

The helper matches three strings in git's words: the url whole, the url's
authority as written, and that authority percent-decoded. The probes show two
ways git's text gets past it.

**A form the helper does not match.** Findings 1, 2 and 3 are each a string git
prints that is none of the three, and each is a new form:

- Finding 1: the authority of a url other than the one read from
  `remote.origin.url` (the pushurl, or the result of an `insteadOf` rewrite).
- Finding 2: the username in git's own percent-encoding, where that differs from
  both the written and the decoded form.
- Finding 3: the authority without its port (`git://` with a bare userinfo), or
  without its brackets and port (`ssh://` with a bracketed host).

**A relay not routed through the helper.** Finding 4.

Findings 5 and 6 are neither: 5 is noise from the decoding step with the text
still cut, 6 is a line no test guards.

Which line git's text reaches at each relay of finding 4, by reading each site.
"Agent line" is `gitlore_say_for_agent_or_user`'s first argument, printed when
`CLAUDECODE` is set; "user line" is its second.

| Site | git's text reaches | How |
| --- | --- | --- |
| `scripts/lib/rewrite-guard.sh:35` | user line | the agent line is a fixed sentence ending "The user has git's message." |
| `scripts/cross-rewrite.sh:141`, `:156`, `:205` | both | `refuse` prints one line to stderr, with no `CLAUDECODE` branch |
| `scripts/record-rewrite.sh:99`, `:154` | both | `refuse` prints one line to stderr, with no `CLAUDECODE` branch |
| `scripts/lib/session-memory.sh:129`, `:172` | user only | `add_report_each`: git's text to `systemMessage`, a fixed sentence to `additionalContext` |
| `scripts/lib/session-tiers.sh:90`, `:127` | user only | `add_sysmsg`: `systemMessage` only |

The session-start sites do not branch on `CLAUDECODE`: their two channels are
the hook's `systemMessage`, shown to the user, and its `additionalContext`,
given to the agent.

The forms of findings 1 to 3 pass through the relays that do call the helper.
Where git's text goes at those, by reading:

| Site | git's text reaches | How |
| --- | --- | --- |
| `scripts/lib/resolve-merge-stores.sh:165` | both | the two arguments are identical |
| `scripts/lib/resolve-push.sh:208` | both | identical arguments at `:240` and `:242`, and at `:264` and `:266`; not printed on the unreachable branch |
| `scripts/lib/resolve-push.sh:289` | both | identical arguments in both arms |
| `scripts/lib/resolve-push.sh:323` | both | printed to stderr with no branch |
| `scripts/lib/resolve-unresolvable.sh:171`, `:195` | both | printed to stderr with no branch |
| `scripts/resolve.sh:150`, `:216` | both | printed to stderr with no branch |
| `scripts/lib/resolve-merge-prepare.sh:269` | user line | the agent line says "The user has the remote's url and git's words." |
| `scripts/add-tier.sh:198`, `scripts/lib/add-tier-seed.sh:55`, `:59` | both | `die` prints to stderr with no branch |
| `scripts/add-tier.sh:230` | both | joined to `warnings`, printed to stdout at `:284` with no branch |

Finding 1 was probed on the helper with the url the eight `config --get` sites
read; the add-tier sites pass the url from the intent, and an `insteadOf`
rewrite of it was not probed there.
