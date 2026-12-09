# site-head-meta Specification

## Purpose

Defines the head-meta suite rendered on every generated page: the identity chrome (generator, author link, icons, manifest, robots, usage-rights), SEO and social fields that mirror each page's title, description, and URL, the JSON-LD structured-data block, and the static assets that serve them.

## Requirements

### Requirement: Every page carries the head identity chrome
Every generated page's head SHALL carry the site's identity chrome: the generator credit (blogatto), the author link to `humans.txt`, the icon links — apple-touch-icon (180×180), favicon 32×32 and 16×16 — the site webmanifest, the robots directive (`index,follow`), and the usage-rights declaration (`CC-BY-NC-ND`).

#### Scenario: Chrome on every page
- **WHEN** the home page, a post page, and the not-found page are rendered
- **THEN** each head carries the generator meta, the humans.txt author link, the three icon links, the manifest link, the robots meta, and the usage-rights meta

### Requirement: SEO and social fields mirror each page
Every page's head SHALL carry a single meta description (the page's own), the fixed site-level keywords, and Open Graph plus Twitter fields that mirror the page: `og:title`, `og:description`, `og:url`, and `og:locale` carry the page's title, description, canonical URL, and locale — alongside the fixed site-level `og:type` (website) and `twitter:card` (summary_large_image). The social image mirrors the page too: a post page whose post has a local OpenGraph derivative carries that derivative as `og:image` and `twitter:image`, with `og:image:width` 1200 and `og:image:height` 630; a post with no local derivative, the home page, and the not-found page carry the site logo. `og:locale` and the description follow the page's language: the site's `es_CL` and the Spanish site description on default pages — the default home, default-language post pages, and the not-found page — and each translated page's own locale and description from the site's language configuration, on both the translated post variants and the translated home pages.

#### Scenario: The home mirrors the site identity
- **WHEN** the default home page is rendered
- **THEN** og:title, og:description, and og:url carry the site title, the Spanish site description, and the site URL, with their Twitter counterparts matching

#### Scenario: A translated home mirrors its language
- **WHEN** a translated home page is rendered
- **THEN** og:title carries the site title, og:description and the meta description carry that language's translated site description, og:url carries that home's own URL, and og:locale carries that language's locale

#### Scenario: A post page mirrors the post
- **WHEN** a post page is rendered from the post template
- **THEN** og:title, og:description, and og:url carry the post's title, description, and post URL, and the page keeps exactly one meta description

#### Scenario: A post page carries its OpenGraph derivative
- **WHEN** a post with a local OpenGraph derivative is rendered, in any of its language variants
- **THEN** og:image and twitter:image carry that derivative's absolute site URL
- **AND** og:image:width carries 1200 and og:image:height carries 630

#### Scenario: A post without a derivative keeps the logo
- **WHEN** a post page is rendered for a post with no local OpenGraph derivative
- **THEN** og:image and twitter:image carry the site logo

#### Scenario: The not-found page mirrors its title
- **WHEN** the not-found page is rendered
- **THEN** og:title carries "404 — Ninjas.cl" and og:url carries the site's `404.html`

#### Scenario: Default pages carry the site locale
- **WHEN** the default home page, a default-language post page, or the not-found page is rendered
- **THEN** og:locale carries the site's `es_CL`

#### Scenario: Translated variants carry their own locale
- **WHEN** a post's translated variant page or a translated home page is rendered
- **THEN** og:locale carries that language's own locale from the site's language configuration

### Requirement: Every page carries the structured-data block
Every page's head SHALL carry a JSON-LD script (type `application/ld+json`) served unescaped so the JSON parses. The home page and the not-found page carry the site-level BlogPosting: headline "Ninjas Chile (Ninjas.cl)", the site description, the 2026-11-21 relaunch date, `@CLSource` as author, the site's og image, and Ninjas.cl as publisher with its logo. A post page's BlogPosting mirrors the post: headline, description, image, canonical URL, and last-update date from the post's own fields, with the same author and publisher — every string escaped so the JSON stays parseable whatever the post's title and description contain.

#### Scenario: The structured-data script ships unescaped
- **WHEN** any generated page's markup is inspected
- **THEN** the ld+json script carries the BlogPosting fields as parseable JSON, with the site description unescaped inside it

#### Scenario: A post page mirrors the post
- **WHEN** a post page is rendered from the post template
- **THEN** the JSON-LD BlogPosting carries the post's title as headline, the post's description, the post's og image, the post's URL, and the post's date as its last-update date

#### Scenario: The home keeps the site-level block
- **WHEN** the home page or the not-found page is rendered
- **THEN** the JSON-LD BlogPosting keeps the site-level headline, description, og image, and relaunch date

#### Scenario: Quoted titles stay parseable
- **WHEN** a post's title contains a double quote
- **THEN** the post page's JSON-LD still parses, with the quote escaped inside the headline

### Requirement: The head's assets ship with the site
The head's referenced assets SHALL ship from the site's own static directory: apple-touch-icon.png, favicon-32x32.png, favicon-16x16.png, site.webmanifest, humans.txt, and logo_og.png are included in the generated site output.

#### Scenario: Referenced assets resolve
- **WHEN** the site is generated
- **THEN** every head-referenced asset file is present in the output and resolves at its linked path
