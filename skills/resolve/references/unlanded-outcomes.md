# Summarizing a continuation that did not exit 0

What remains of a non-zero or denied continuation of `/gitlore:resolve` after
**Loop**. An outcome Loop resolved is reported from Loop's own output. The
`memory merge prepared`, `no MERGE_HEAD` and `moved while` entries below apply
when Loop did not exit 0. Read this when the continuation did not exit 0, or was
denied.

- A merged-index or conflict-marker line a re-synthesis drew again: the merge stays
  prepared. Relay the lines and the files they name verbatim, say the merge is
  unlanded, and name `/gitlore:resolve` as what picks it up.
- A message-file, message-build or refused-commit line: relay it with whatever the
  failing command printed above it. The merge stays prepared; the remedy is to fix
  that cause and run `/gitlore:resolve` again.
- A `gitlore: memory merge prepared` line: the merge landed, and local `live`
  does not carry it until the fresh merge lands. Report the fresh one from Loop's
  output.
- A `holds a merge state file but no MERGE_HEAD` line: the continuation committed
  nothing. Say the merge is unlanded unless Loop's output says it landed, and
  relay Loop's lines.
- A `moved while the merge was being committed` line: the merge commit exists.
  Where Loop's output says HEAD is restored to it or already carries it, say the
  merge is recovered, do not say `live` carries it, and name `/gitlore:resolve`,
  once Loop's failure is fixed, as what advances `live`. Otherwise say the merge
  is not on HEAD or `live`, and relay Loop's lines with the commands they print.
- A `pushing '…' failed, and not because of divergence` line: report the merge as
  landed and the advance of local `live` as failed. Relay the line as printed,
  with any text of git's under it; when it names a file, git's reason is there.
  The line prints no remedy: the merge commit is in the store, so say that the
  advance of `live` is what failed and that no merge fixes it.
- A denied continuation: say the synthesis is approved and staged and the merge is
  unlanded, and hand over the continuation command verbatim. The user lands it
  either by running it with a `!` prefix or by asking for it by name, after which
  this session runs it; continue from its output as from the sub-agent's report
  — **Loop**, then **Resume commit**.
- An unrecognised non-zero outcome: relay the output verbatim with its exit status,
  as a state to inspect, not a landing to report.
