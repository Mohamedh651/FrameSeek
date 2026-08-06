# FrameSeek

Search your iPhone's camera roll by describing what you're looking for — "dog running on
the beach," "birthday cake," "sunset over the city" — instead of scrolling. Search runs
entirely **on-device**: no photo or query ever leaves your phone.

<!-- TODO: replace with a real capture once recorded — see Scripts/ for nothing needed here,
     just drop the file at docs/media/demo.gif and this will render on GitHub. -->
![demo](docs/media/demo.gif)

## Why this exists

The built-in Photos search is limited to a fixed set of pre-tagged categories. FrameSeek
uses an on-device vision-language model (Apple's **MobileCLIP**) so you can search with
whatever phrasing actually comes to mind, ranked by relevance — no server, no per-request
API cost, works offline.

## Features

- Natural-language photo search over your entire library, ranked by relevance
- Fully on-device inference (Core ML) — private and offline
- One-time background indexing; incremental re-indexing as new photos are added
- Native SwiftUI, iOS 17+

## Tech stack

- **Swift / SwiftUI** — native iOS app
- **Core ML** — running Apple's MobileCLIP-S2 image and text encoders on-device
- **PhotoKit** — reading and observing the photo library
- **SQLite** (via the raw C API, no wrapper library) — persisting photo embeddings
- **Accelerate** — fast vector similarity search

## Setup

The MobileCLIP Core ML models aren't committed to this repo — the text encoder's weights
alone are ~121MB, over GitHub's 100MB file-size limit — so they need to be fetched
separately from [Apple's Hugging Face repo](https://huggingface.co/apple/coreml-mobileclip)
(`mobileclip_s2_image.mlpackage` and `mobileclip_s2_text.mlpackage`) and placed under
`FrameSeek/ML/Resources/` before building. Then open `FrameSeek.xcodeproj` and build/run on
a physical iPhone (Core ML runs far faster on real Neural Engine hardware than in the
Simulator).

## Testing

Unit tests cover the CLIP tokenizer and the similarity-ranking math — both deterministic,
pure-logic pieces that don't need a device or a live model to verify. Run with `⌘U` in
Xcode, or `xcodebuild test`.

## Credits

MobileCLIP model and the BPE tokenizer implementation are Apple's; the overall on-device
CLIP-search architecture follows prior art from the open-source app
[Queryable](https://github.com/mazzzystar/Queryable). Full attribution and licenses in
[`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md).
