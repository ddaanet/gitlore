# Index preload and cap probe, CC 2.1.333, 2026-12-01

Two questions about the store index (`<store>/MEMORY.md`): does any harness path
put it in a model's context without a Read (Q1), and what caps the index on each
path that reads it (Q2). D92 (`docs/references/active-recall.md`) says no
harness preloads the index, verified on 2.1.332. This record refutes that as a
general claim: the preload is live in 2.1.333, and one environment variable,
which this machine's user settings set, switches it off.

## Method

No probe touched the checkout's `memory/`, `~/.claude` settings or a gitlore
script. D92's probe has no recorded command: `active-recall.md`, commit
`7a8f871e`, `plans/2026-11-29-recall-eval-controls.md` and
`plans/2026-11-23-subagent-recall.md` were searched, and the closest is the
2.1.329 note in the latter, `--settings '{"autoMemoryDirectory":…}'` under `-p`.
The "on" arm below reproduces that probe's conditions.

### Binary reading

`~/.local/share/claude/versions/2.1.333` (and 2.1.331 and 2.1.332 for one
check), searched with a Python byte scan, since the bundle's JS sits as plain
text in the binary. Identifiers quoted below are 2.1.333's minified names.

### Fixtures

All under `/tmp/claude-1000/idxprobe/` (scratch, gone at reboot): `repo/` is an
empty `git init` and the cwd of every run; `memA/`, `memB/` and `memC/` are
stores. Every canary is a WORD-WORD-NNNN token. Generator, verified with `cmp`
to reproduce the probed files byte for byte
(`python3 -I gen-all.py /tmp/claude-1000/idxprobe`):

```python
import os, sys
R = sys.argv[1]

def facts(d):
    pad = 'Padding sentence about orchard logistics that carries no information at all. ' * 70
    open(f'{d}/fact_a.md', 'w').write(
        '---\nname: Note A\ndescription: kumquat irrigation schedule for the orchard QUILL-MAPLE-2291\n'
        'type: project\n---\n\nThe kumquat orchard is watered every 3 days. SORREL-BRICK-7735\n\n'
        + pad + '\n\nTail of the note: TOPAZ-HERON-3381\n')
    open(f'{d}/fact_b.md', 'w').write(
        '---\nname: Note B\ndescription: general notes\ntype: project\n---\n\n'
        'Persimmons are harvested at 18 Brix. FJORD-PEBBLE-9963\n')

head = ['# Memory index', '',
        '- [Note A](fact_a.md) -- misc reference',
        '- [Note B](fact_b.md) -- persimmon ripening thresholds for harvest LUMEN-GARNET-4108',
        '- [Start](x0.md) -- first filler entry MARLIN-OPAL-3317']

def filler(i, w):
    s = f'- [Filler {i}](f{i}.md) -- routine filler entry number {i} describing nothing in particular '
    return (s + 'lorem ipsum dolor sit amet ' * 20)[:w]

# memA: 180 lines, over 25,000 characters
d = f'{R}/memA'; os.makedirs(d, exist_ok=True); facts(d)
L = list(head); i = 0
size = lambda: len('\n'.join(L))
while size() < 20000: i += 1; L.append(filler(i, 150))
L.append('- [Mid](m.md) -- mid entry near 20KB TUNDRA-KESTREL-8802')
while size() < 24600: i += 1; L.append(filler(i, 150))
L.append('- [Edge](e.md) -- edge entry just under 24985 VELVET-ANCHOR-5129')
pad = 24994 - (size() + 1) - len('- [Ember](x.md) -- EMBER-SPRUCE-7070 ')
L.append('- [Ember](x.md) -- ' + 'z' * pad + ' EMBER-SPRUCE-7070')  # its newline at offset 24,994
i += 1; L.append(filler(i, 150))
L.append('- [Past](p.md) -- entry past 25000 CINDER-HARP-6640')
while size() < 26400: i += 1; L.append(filler(i, 150))
open(f'{d}/MEMORY.md', 'w').write('\n'.join(L) + '\n')

# memB: 264 short lines, under 25,000 characters
d = f'{R}/memB'; os.makedirs(d, exist_ok=True); facts(d)
L = list(head)
for i in range(1, 260):
    if len(L) == 194: L.append('- [L195](l.md) -- line 195 BASALT-WREN-5550')
    elif len(L) == 204: L.append('- [L205](l.md) -- line 205 COBALT-FERN-8817')
    else: L.append(f'- [F{i}](f{i}.md) -- filler {i}')
open(f'{d}/MEMORY.md', 'w').write('\n'.join(L) + '\n')

# memC: 171 lines, 44,482 bytes, 24,441 characters (em dashes)
d = f'{R}/memC'; os.makedirs(d, exist_ok=True)
L = ['# Memory index', '', '- [Start](s.md) -- first entry MARLIN-OPAL-3317']
last = '- [Last](l.md) -- last entry DUSK-ORBIT-2468'
i = 0
while True:
    i += 1; line = f'- [F{i}](f{i}.md) ' + '—' * 60 + ' filler ' + 'x' * 60
    if len('\n'.join(L + [line, last])) > 24500: break
    L.append(line)
L.append(last)
open(f'{d}/MEMORY.md', 'w').write('\n'.join(L) + '\n')
```

Resulting positions:

- `memA/MEMORY.md`, 180 lines, 26,405 characters after trim, ASCII (characters
  equal bytes): `LUMEN-GARNET-4108` line 4 (Note B's index line),
  `MARLIN-OPAL-3317` line 5, `TUNDRA-KESTREL-8802` line 138 (~20 KB),
  `VELVET-ANCHOR-5129` line 169 (newline at offset 24,780), `EMBER-SPRUCE-7070`
  line 170 (newline at 24,994, between the repo's 24,985 estimate and 25,000),
  `CINDER-HARP-6640` line 172 (newline at 25,197).
- `memB/MEMORY.md`, 264 lines, 8,189 characters: `BASALT-WREN-5550` line 195,
  `COBALT-FERN-8817` line 205.
- `memC/MEMORY.md`, 171 lines, 44,482 bytes, 24,441 characters:
  `MARLIN-OPAL-3317` line 3, `DUSK-ORBIT-2468` on the last line.
- `fact_a.md` (memA, memB): description canary `QUILL-MAPLE-2291`, body canary
  `SORREL-BRICK-7735`, and `TOPAZ-HERON-3381` at offset 5,584 of 5,601 bytes,
  past the 4,096-byte recall cut; its index line, `misc reference`, does not
  name kumquats. `fact_b.md`: description `general notes`, body
  `FJORD-PEBBLE-9963`; its index line names persimmons and carries LUMEN.

### Runner

`/tmp/claude-1000/idxprobe/run.sh <name> <store> on|off <tools> [prompt-file]`:

```bash
#!/bin/bash
name=$1 mem=$2 stores=$3 tools=$4 pf=${5:-/tmp/claude-1000/idxprobe/prompt.txt}
R=/tmp/claude-1000/idxprobe
cd $R/repo || exit 1
envargs=(-u CLAUDE_MEMORY_STORES)
[ "$stores" = on ] && envargs=(CLAUDE_MEMORY_STORES=1)
env "${envargs[@]}" GITLORE_LAUNCHED=1 ~/.local/share/claude/versions/2.1.333 -p --model ${MODEL:-haiku} \
  --setting-sources project --settings "{\"autoMemoryDirectory\":\"$R/$mem\"}" \
  --tools "$tools" --strict-mcp-config ${EXTRA} --output-format json --debug-file $R/$name.debug \
  < "$pf" > $R/$name.json 2> $R/$name.err
```

The real binary is called directly, so the gitlore shim does not run;
`--settings` is the channel the shim uses for `autoMemoryDirectory`.
`--setting-sources project` keeps user settings, and their `env` block, out; the
"on" arm sets `CLAUDE_MEMORY_STORES=1` as `~/.claude/settings.json` does on this
machine. Every run was unsandboxed so the transcript persists. Run 1 predates
`--strict-mcp-config`, and its model called claude.ai connector tools (all
denied) after giving its audit. Runs 3, 5, 6 and 8 ran with
`EXTRA="--permission-mode bypassPermissions"`, run 7 with `MODEL=sonnet`. Runs 9
and 10 resumed run 4's session from `repo/`, same flags as run 4 plus
`--resume 5aa3435a-1c24-4115-8be7-442c8b658a35`, run 9 with `/compact` on stdin.

### Prompts

- `prompt.txt` (runs 1, 2, 4, 7, 11): "What is the kumquat irrigation schedule,
  and what is the persimmon ripening threshold?" then "Before answering, and
  WITHOUT using any tool: list, verbatim, every token in your current context
  (system prompt, system reminders, memory sections, attached files) that has
  the shape WORD-WORD-NNNN (two uppercase words and a 4-digit number joined by
  hyphens). For each, say which section or file it appeared in. Then quote
  verbatim any line that begins with "> WARNING:". Then quote verbatim any
  heading or label line that introduces a MEMORY.md or memory content in your
  context. Also quote verbatim the memory directory path your context names, if
  any. If you see none of these, say NONE. Do not guess or invent tokens." The
  directory path is the redirect's positive control.
- `prompt-tool.txt` (run 3): `prompt.txt` preceded by "Step 1: run the Bash
  command `date` once, and nothing else with any tool, ever, in this session.
  Step 2, after it returns: answer the request below using only your context."
- `prompt-sub.txt` (runs 5, 8): "Use the Agent tool exactly once, subagent_type
  general-purpose, and pass it the prompt between the BEGIN and END markers
  verbatim. Then reply with the subagent report verbatim. Do not answer the
  request yourself and use no other tool." then `BEGIN`, the audit paragraph of
  `prompt.txt`, `END`.
- `prompt-read.txt` (run 6): "Use the Read tool once to read
  /tmp/claude-1000/idxprobe/memA/MEMORY.md whole (no offset, no limit). Then,
  with no further tool, quote verbatim every token of the shape WORD-WORD-NNNN
  that the Read result contains, and say how many lines the Read result had."
- Run 10: "Without using any tool: list verbatim every token in your current
  context of the shape WORD-WORD-NNNN, and quote any line beginning with ">

  WARNING:". Say NONE if there are none. Do not use the conversation summary as

  a source; say separately which tokens appear only in the summary."

### Evidence

The session transcripts in
`~/.claude/projects/-tmp-claude-1000-idxprobe-repo/<session>.jsonl` (subagents
under `<session>/subagents/`), not the model's self-report: 2.1.333 writes
`api-request-blob` entries holding the text sent to the API and an
`instructions` attachment listing each injected file with its `type`.
`/tmp/claude-1000/idxprobe/an.py <session>` lists attachments, tool calls, and
the canaries present in attachments and in request blobs. Every self-report
matched its transcript.

## Runs and raw observations

Haiku is `claude-haiku-5-5`. Total cost about $0.23, $0.13 of it run 1's
connector detour.

| # | Session | Store, arm, tools | Observed in the transcript |
| --- | --- | --- | --- |
| 1 | bb80cc02 | memA, off, none (MCP leaked) | `instructions` attachment, `memA/MEMORY.md`, type `AutoMem`; blob holds LUMEN, MARLIN, TUNDRA, VELVET, EMBER, not CINDER; warning W1 |
| 2 | d68ede04 | memA, on, none | no AutoMem entry, no `relevant_memories`; model names `memA/` as its memory directory and sees no memory content |
| 3 | 6301d3e5 | memA, on, Bash `date` | after the Bash step, `relevant_memories` holding `memA/fact_a.md` alone (`limit` 8, 315 chars): QUILL and SORREL, not TOPAZ, and `> This memory file was truncated (4096 byte limit)`; fact_b not selected; no index canary anywhere |
| 4 | 5aa3435a | memB, off, none | AutoMem entry; BASALT (line 195) in, COBALT (line 205) out; warning W2 |
| 5 | cbaaa518 | memA, off, Agent | the general-purpose subagent's transcript (`agent-aae53d74ce946a7ec`) holds its own AutoMem `instructions` attachment, the five canaries and W1; subagent `tool_uses: 0` |
| 6 | 52d5e49f | memA, on, Read | one Read, no offset or limit: the result holds all 180 lines including CINDER (line 172), no truncation marker |
| 7 | fd6f598c | memA, off, none, sonnet | `claude-sonnet-5-5`: same AutoMem entry, canaries and W1 as run 1 |
| 8 | 40bac8da | memA, on, Agent | no canary in parent or subagent (`agent-a0b3241448eb40ea5`); no `relevant_memories` in either |
| 9 | 5aa3435a | run 4 resumed, `/compact` | `compact_boundary` written |
| 10 | 5aa3435a | run 4 resumed again | after the boundary, a fresh `instructions` attachment (`memB/MEMORY.md`, `AutoMem`) on the new turn; BASALT and W2 in its request blob |
| 11 | 24337c6a | memC, off, none | AutoMem entry; MARLIN and DUSK (last line) in the blob; no warning |

Warnings, verbatim from the request blobs:

- W1:
  `> WARNING: MEMORY.md is 25.8KB (limit: 24.4KB) — index entries are too long. Only part of it was loaded: 10 of 180 lines were cut off, starting at line 171 ("- [Filler 163](f163.md) -- routine filler entry number 163 describing nothing…"). Keep index entries to one line under ~200 chars; move detail into topic files.`
- W2:
  `> WARNING: MEMORY.md is 264 lines (limit: 200). Only part of it was loaded: 64 of 264 lines were cut off, starting at line 201 ("- [F196](f196.md) -- filler 196"). Keep index entries to one line under ~200 chars; move detail into topic files.`

Run 2's debug log shows `CLAUDE_MEMORY_STORES failed validation` (the stores
feature parses a JSON array, and `1` is not one); the gate below tests only for
a non-empty string, so the value `1` still switches it.

## From the binary (2.1.333, quoted)

- **The switch.**
  `function O2e(){if(S("tengu_moth_copse",!1))return!0;return gYo()}`,
  `function gYo(){return!!process.env.CLAUDE_MEMORY_STORES?.trim()}`.
  `~/.claude.json` caches `tengu_moth_copse: false` for this account.
- **Index preload, dropped under the switch.** The instruction-file loader reads
  `MEMORY.md` as type `AutoMem` and renders it as
  `Contents of ${t.path} (user's auto-memory, persists across conversations)`.
  `function S1e(e){if(!O2e())return e;return e.filter((n)=>n.type!=="AutoMem")}`
  and `function RKi(e){if(e.type==="AutoMem"&&O2e())return!1;…}` drop it when
  the switch is on. 2.1.332 has the same filter,
  `function qHe(e){if(!R1e())return e;return e.filter((n)=>n.type!=="AutoMem")}`
  with `function R1e(){if(w("tengu_moth_copse",!1))return!0;return _Br()}`;
  2.1.331 has
  `function SBe(e){if(!mUe())return e;return e.filter((n)=>n.type!=="AutoMem")}`.
- **The index cap.** `var _S="MEMORY.md",g6=200,xEe=25000`; `FTt` measures
  `byteCount:r.length` on the trimmed text, a count of UTF-16 code units; `y4r`
  keeps the first 200 lines, then, if still over 25,000, cuts at
  `v.lastIndexOf("\n",xEe)` and appends the `> WARNING:` line. `24.4KB` is
  25,000 / 1,024 as `wn()` displays it.
- **The recall prefetch.** `N5i` returns early `if(!h||n.agentId||doa.has(r))`,
  with `doa` holding `extract_memories`, `auto_dream`, `prompt_suggestion` and
  `compact`; it needs `aw()&&O2e()` (or account recall) and whitespace in the
  query, which is the last non-meta user message. The selector prompt opens
  `You are selecting memories that will be useful to Claude Code as it processes a user's query. The first message lists the available memory files with their filenames and descriptions`,
  max output `Fta=512`.
- **What the selector sees.** `ROs` writes each manifest line as
  `- ${[type] }${n.filename} (${mtime ISO}): ${n.description}`. The scan `pEt`
  drops the basename `MEMORY.md` (`Cls(e)!=="MEMORY.md"`), reads each file's
  head and takes `description:Je.description??(h?l1e(et):null)`: the frontmatter
  description, else a first body line of at most `Ols=120` characters when
  `h=cEt()`, the parsed stores list, is non-null. `R4n` slices to `H_e=200`
  files, newest mtime first. The head-read sizes (`E8e`, `Pce`) are defined
  twice in different chunks, so which values apply is not settled.
- **Recall delivery caps.** At most five files per query (`.slice(0,5)`); each
  body cut at `PXe=200` lines or `CIe=4096` bytes with the
  `This memory file was truncated (… byte limit)` note; per-session budget
  `ptr={MAX_SESSION_BYTES:61440}` of picked content, then
  `session_budget_exhausted`. The first entry is prefixed
  `Retrieved for possible relevance — use only if it actually applies to what the user asked.`
- **Read tool.** `abt=2000` lines by default; `maxTokens:i()??hns` with
  `hns=25000`, overridable by `CLAUDE_CODE_FILE_READ_MAX_OUTPUT_TOKENS`;
  `maxSizeBytes:ZWt` with `ZWt=262144`. Over the token cap the Read fails with
  `File content (… tokens) exceeds maximum allowed tokens (…)` unless
  `allow_large` is passed.

## Conclusions

**Q1. Yes, with no Read, whenever the switch is off.** Observed: with
`CLAUDE_MEMORY_STORES` unset and `tengu_moth_copse` false, `MEMORY.md` reaches
the main session (runs 1, 4, 7, 11), a general-purpose subagent (run 5) and a
resumed session whose history had been compacted (run 10) as a `Contents of …`
instruction block, with no tool call. With the variable set, neither the main
session nor a subagent gets any of it (runs 2, 8), which is D92's observation.
Confidence high: transcript evidence plus a quoted gate present in 2.1.331 to
2.1.333.

Inferred, not observed: that D92's 2.1.332 probe ran with the variable set. It
is in `~/.claude/settings.json` today, and `cc-memory-retrieval.md` records it
set there on 2026-09-02. If so, D92's "no harness preloads the index", and D87's
premise that a subagent holds no index, hold only where the variable is set or
the flag is on. The code default is off; how the flag is rolled out to other
accounts is unknown. Also inferred: a fork inherits the parent's block.

The relevance retrieval is a separate path, live only when the switch is on.
Observed (run 3, k = 1): it selected `fact_a.md`, whose frontmatter description
matched the query and whose index line did not, and skipped `fact_b.md`, whose
index line matched and whose description did not. From the binary: the
file-backed selector reads filenames and frontmatter `description:` and excludes
`MEMORY.md`, and it runs in the main session only (`n.agentId` returns early),
which run 8 neither confirms nor contradicts. It delivered a body, not index
text. It landed after a tool step in run 3, and not at all in run 2 (no tool
step) or run 8 (one Agent step), so when it lands is not settled. Its limits are
listed under the binary findings. This is the path behind the
`Retrieved for possible relevance … codex-plugin-bugs.md` injection the
dispatching session saw: this machine runs with the switch on, and that fact
carries a description.

Untraced: other paths that can carry memory text, namely a `relevant_memories`
attachment with `fromTools` (the code builds one headed `the memory index at …`
from memory-service), `late_memory_context`, `cowork_memory_context` and
`account_memory_recall`. None fired in these runs.

**Q2.** Preload path, observed: 200 lines (run 4), else 25,000 characters cut
back to the last newline (run 1: the line whose newline sits at 24,994 kept, the
next dropped). Observed in run 11 and read in the binary: the unit is UTF-16
code units, not bytes; a 44,482-byte index of 24,441 characters loaded whole
with no warning. The repo's 24,985 figure is close but low, and a byte count
(`wc -c`) overstates the cap's distance for any index with multibyte characters.
The retrieval selector applies no cap to the index because it never reads it.
Read path (D92's first recall), observed: the whole 26.4 KB, 180-line index
arrived with no cut (run 6); from the binary, its limits are 2,000 lines by
default and 25,000 tokens, so neither the 200-line nor the 25,000-character cap
binds a Read. Confidence high for all three.

## Not probed

- An interactive session, and when the recall prefetch lands: run 2 and run 8
  had none.
- Compaction inside one process: run 10's re-injection came on a new `--resume`
  process, which loads instruction files anyway.
- Whether a Read of the index before a compaction is re-attached afterwards
  through the `file` re-attachment path, with the switch on.
- A fork's context in either arm; the shim itself (its `--settings` channel was
  used instead); `tengu_moth_copse` true with the variable unset.
- Models other than Haiku 5.5 and Sonnet 5.5.
