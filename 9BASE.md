# Historical 9base chm2pdf downstream

**Status: Historical Downstream.** Documentation reconstructed from repository history on 8 October 2026.

The CHM-to-PDF converter originated with Massimo Sandal and Chris Karakas. This repository is a GitHub fork of [Arnoques/chm2pdf](https://github.com/Arnoques/chm2pdf), retaining upstream code, copyright and [LICENSE](LICENSE). Poyraz's additions are local adaptation work, not original authorship of the converter.

Süleyman Poyraz (`Zaryob`) authored two fork-specific commits on 13 September 2020: [61b6b6a7](https://github.com/9base/chm2pdf/commit/61b6b6a7306484df9392c4859c067f623006b4f2) adds Python 3 compatibility handling, and [e5fb777e](https://github.com/9base/chm2pdf/commit/e5fb777e4601d7227dfd51631753a3b8c11f049e) updates version metadata. The technical patch changes printing, decoding and text-file handling; adds `pychm` and `sgmllib3k` requirements; and records Poyraz alongside the upstream authors in the legacy [README](README), script and setup metadata.

Before documentation curation, the sole `master` branch was two ahead and none behind the audited Arnoques `master`, with local changes in `README`, `chm2pdf`, `requirements.txt` and `setup.py`. Those historical modifications justify Historical Downstream rather than a plain preserved-reference classification. The later repository last-push timestamp is not the date of these source changes.

The inherited [README.md](README.md) and legacy [README](README) remain intact. Runtime dependencies and Python compatibility have not been tested against current environments. This archival reconstruction adds no source fixes, new supported-version promises or license changes.
