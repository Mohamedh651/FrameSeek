# FrameSeek

Search your iPhone's camera roll by describing what you're looking for — "dog running on
the beach," "birthday cake," "sunset over the city" — instead of scrolling. Search runs
entirely **on-device**: no photo or query ever leaves your phone.

You can also **ask your photos questions** in plain English: "Where was I on Dec 1st?",
"When did I last see snow?", "How many photos of dogs do I have?"

<p align="center"><img src="docs/media/demo.gif" alt="FrameSeek demo: searching for 'dog at the beach', then asking 'Where was I on Dec 1st?'" width="300"></p>

## Engineering highlights

- **On-device machine learning:** Apple's MobileCLIP image and text encoders run through Core ML
  and turn photos and queries into 512-dimension vectors.
- **Fast ranking:** cosine similarity over the whole library in one Accelerate matrix multiply.
  Ranking 10,000 vectors takes about 5 ms on an M2 Mac (median of 40 runs, ranking step only).
  See [`SimilaritySearch.swift`](FrameSeek/Search/SimilaritySearch.swift).
- **Persistent index:** embeddings are stored in SQLite through its C API, so each photo is
  encoded only once. See [`EmbeddingStore.swift`](FrameSeek/Data/EmbeddingStore.swift).
- **Questions in plain English:** Apple's on-device Foundation Models LLM, with a rule-based
  parser as a fallback. See [`RuleParser.swift`](FrameSeek/Chat/RuleParser.swift).

## Why this exists

The built-in Photos search is limited to a fixed set of pre-tagged categories. FrameSeek
uses an on-device vision-language model (Apple's **MobileCLIP**) so you can search with
whatever phrasing actually comes to mind, ranked by relevance — no server, no per-request
API cost, works offline.

## Features

- Natural-language photo search over your entire library, ranked by relevance
- **Ask tab** — a chat that answers questions about your photos:
  - *where* you were on a day ("Where was I on Dec 1st?") — map pins plus place names
  - *when* something last happened ("When did I last see snow?")
  - *what* you have from a time ("Show me food from last month")
  - *how many* photos match ("How many photos of dogs do I have?")
- Fully on-device inference (Core ML) — private and offline
- One-time background indexing; incremental re-indexing as new photos are added
- Native SwiftUI, iOS 26+

## How the Ask tab works

1. **Understand the question.** Dates ("Dec 1st", "last friday", "last month", "2025")
   are parsed with hand-written rules plus `NSDataDetector`. The question type and the
   thing you're looking for come from Apple's on-device **Foundation Models** LLM when
   Apple Intelligence is available. When it isn't, a rule-based parser takes over.
2. **Find the photos.** The question's date range filters the library by capture date.
   The subject ("snow", "dogs") is embedded with the same MobileCLIP text encoder used by
   search. Only photos scoring above a relevance cutoff are kept.
3. **Answer.** Each photo's GPS location is grouped into nearby clusters and named with
   MapKit's reverse geocoder. The answer is shown as text, a map, and the matching photos.

**Privacy note:** search and question parsing never leave the phone. Place names are the
one exception: they come from Apple's geocoding service, which receives the photo's
*coordinates* (never the photo itself).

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

Unit tests ([`FrameSeekTests`](FrameSeekTests)) cover the CLIP tokenizer, similarity ranking,
the SQLite store, and the question parser. Run them with `⌘U` in Xcode, or:

```bash
xcodebuild test -scheme FrameSeek -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
```

## Credits

MobileCLIP model and the BPE tokenizer implementation are Apple's; the overall on-device
CLIP-search architecture follows prior art from the open-source app
[Queryable](https://github.com/mazzzystar/Queryable). Full attribution and licenses in
[`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md).

The photos in the demo GIF are public-domain / CC0 images from Wikimedia Commons, loaded
into a Simulator with made-up dates and locations.
