# Plugin icon candidates

The book, `.claude-plugin/icon.png`, is the chosen icon. The brain candidates
are kept in case that choice is revisited.

- `brain-blocky-outlined-arrows.png`: runner-up. A blocky blue side-profile
  brain with one orange fork, the arrows outlined and with larger heads.
- `brain-blocky-plain-arrows.png`: the same brain, with no outline on the arrows
  and smaller heads.
- `brain-organic-azure.png`: the cartoon brain with organic folds, before the
  blocky restyle.
- `brain-blocky-base-1254.png` and `book-base-1254.png`: the full-size Codex
  drawings without arrows. The arrows go on top with `magick -draw`.

Brain arrow, on the 1254 px canvas: a shaft 128 px thick at y 590 from the left
edge, forking at x 620 into two straight branches 28° either side of horizontal.
The heads are 230 long and 260 wide, the tips at x 1170. The outline is
`#02122C`, 30 px each side, drawn as a wider stroke under the `#FF7A00` fill.

Book arrow: a 90 px shaft along the cubic path from 82,592 through 280,540 and
480,548 to the fork at 628,618. The upper branch is controlled by 700,560 and
880,410, its tip at 1172,425. The lower branch is controlled by 720,680 and
900,770, its tip at 1178,748. The heads are 165 long and 210 wide, aligned to
the tangent at each branch's end, with a 9 px outline each side.
