# Translation prototype for discussion

This branch preserves a local exploration of translated images for existing Posts and comic Pools. It is a reference for design discussion, **not** a pull request asking to merge the entire branch. The smaller first step is [PR #2853](https://github.com/e621ng/e621ng/pull/2853), which covers one staff-managed translated image for one Post.

## What this prototype demonstrates

- Language versions store translated images separately from `posts` and `pools`, so the original remains the result in ordinary search and feeds.
- A Pool version maps each translated image to an original Post ID. Its editor shows original and translated previews, page navigation, staged uploads, and ZIP or multi-image matching.
- Published Pool versions can receive translations for new pages of an ongoing comic while earlier translated pages stay visible. Replacing an already published image still requires unpublishing. Missing translations display the original page in the Pool gallery.
- Language switching keeps the normal Post and Pool layout and navigation. Translation pages inherit the original Post's rating and content tags.

## Boundaries

The prototype uses local `storage/translations` files and is not a production storage design. It assumes that permission approved for a Pool covers pages added later; that policy needs staff and developer input before an upstream implementation. The broader proposal and open questions are in [POOL_TRANSLATIONS_PLAN.md](POOL_TRANSLATIONS_PLAN.md).

Only the source code, tests, and documentation are included in this branch. The local database and uploaded comic images are not included.
