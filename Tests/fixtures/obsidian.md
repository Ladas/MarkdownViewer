---
title: Obsidian rendering showcase
type: reference
tags: [obsidian, masthead, callouts]
created: 2026-04-25
version: 1.10
sources:
  - first.md
  - second.md
related: [[Some note]]
owner: {name: Kronk, role: maintainer}
homepage: https://help.obsidian.md/callouts
reviewed:
---

# Callouts

Ordinary text, then an ordinary quote.

> Just a quote, not a callout.

> [!note]
> A `note` callout with **bold** text and a [link](https://example.com).

> [!abstract]
> A `abstract` callout with **bold** text and a [link](https://example.com).

> [!info]
> A `info` callout with **bold** text and a [link](https://example.com).

> [!todo]
> A `todo` callout with **bold** text and a [link](https://example.com).

> [!tip]
> A `tip` callout with **bold** text and a [link](https://example.com).

> [!success]
> A `success` callout with **bold** text and a [link](https://example.com).

> [!question]
> A `question` callout with **bold** text and a [link](https://example.com).

> [!warning]
> A `warning` callout with **bold** text and a [link](https://example.com).

> [!failure]
> A `failure` callout with **bold** text and a [link](https://example.com).

> [!danger]
> A `danger` callout with **bold** text and a [link](https://example.com).

> [!bug]
> A `bug` callout with **bold** text and a [link](https://example.com).

> [!example]
> A `example` callout with **bold** text and a [link](https://example.com).

> [!quote]
> A `quote` callout with **bold** text and a [link](https://example.com).

> [!fixme] Unknown types look like a note
> - one
> - two
>
> ```swift
> let answer = 42
> ```

> [!faq]- Folded by default
> Hidden until opened.
>
> ```mermaid
> graph LR; A[Folded] --> B[Diagram]
> ```

> [!tip]+ Open, but foldable
> Visible straight away.

> [!question] Can callouts be nested?
> > [!todo] Yes, they can
> > > [!example] Several levels deep
> > > Innermost text.

> [!success] Title-only callout

| Column | Value |
|--------|-------|
| a      | 1     |
| b      | 2     |
