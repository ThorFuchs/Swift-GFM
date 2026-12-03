# Swift-GFM 1.2.0 release preparation — dependency convergence

The previous latest published tag is 1.1.0. Native consumer SwiftUI-MD now requires typed AST and table-cell math available on qualified main. Proposed 1.2.0: additive API, unchanged ordinary defaults and existing public enum cases; explicitly raised Swift tools minimum to 6.4. No release or tag is created by this PR.

Prior main `ca4d4781e37b3215364b5e745a5d0e19e6beb76f`: [CI](https://github.com/ThorFuchs/Swift-GFM/actions/runs/46899018223), [CodeQL](https://github.com/ThorFuchs/Swift-GFM/actions/runs/46899018320), [documentation](https://github.com/ThorFuchs/Swift-GFM/actions/runs/46899018466) reported success. Product sources are identical to the already qualified table-math producer `0cbe61ebe8cc513dc314ea121020a7133eb913c1`; later changes are CodeQL workflow pins. The release commit itself still needs its own qualification under RELEASING.md.

Downstream use `from: "1.2.0"` where typed math is required, and compatible lower bounds elsewhere. Preserve actual resolver receipts. Publish only after the release commit is merged, all exact main gates pass, and the maintainer performs the annotated tag and GitHub release. Do not tag an unrelated or moved main.
