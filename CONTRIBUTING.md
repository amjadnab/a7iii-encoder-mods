# Contributing

See the **[Contributing section in the README](README.md#contributing)** for the
full rules. In short:

- **GPL-3.0-only, keep the attribution.** This is a derivative of
  [Arcane Lantern](https://github.com/ArcaneLantern)'s work — don't relicense, and
  don't strip the copyright lines, LICENSE, NOTICE, or the `run.sh` credit banner.
  New files get an SPDX header. See [NOTICE](NOTICE) for the §7 terms.
- **Verify on camera before claiming a mod works** — put the proof in the PR.
  Unverified mods go under *Documented* in [CHANGELOG.md](CHANGELOG.md).
- **Never commit firmware, dumps, `.so`/`.bin`, or anything with a camera serial.**
  Byte offsets are fine. Offsets are firmware-4.04-specific.

Memory patching is at your own risk — mods are RAM-only and revert on battery pull.
