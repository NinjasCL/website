# site-latest-post Specification

## Purpose

Defines the home page's "Entrada más reciente" row: which entry it
shows, where it renders above the featured post, and its shared
presentation and edge behavior.

## Requirements

### Requirement: The latest post row renders above the featured post row
The home's posts section SHALL render a latest-post row above the featured-post row, its heading labeled in the home's language — "Entrada más reciente" on Spanish, "Latest post" on English, "最新の記事" on Japanese, "Postagem mais recente" on Portuguese — led by the site's date-time icon.

#### Scenario: The latest heading precedes the featured heading
- **WHEN** a home page renders with two or more posts in its language
- **THEN** the "Entrada más reciente" heading and its row render above the "Entrada destacada" heading and its row

#### Scenario: The heading speaks the home's language
- **WHEN** a translated home page renders with two or more of its language's variants
- **THEN** the latest heading renders that language's label, not the Spanish one

### Requirement: The latest post is the language's newest entry
The latest row SHALL show the newest entry of the home language's posts — the head of the newest-first catalog — linking that entry's own variant URL on the translated homes.

#### Scenario: The newest entry renders
- **WHEN** a home page renders with posts in its language
- **THEN** the latest row shows the entry with the most recent date, above a featured row showing a different entry

#### Scenario: A translated home shows its own variant
- **WHEN** a translated home page renders with the catalog carrying that language's variants
- **THEN** the latest row shows that language's variant and links its variant URL — never the default-language page

### Requirement: The latest row shares the featured row's presentation
The latest row SHALL render the same row presentation as the featured post: the Sobre nosotros-style row with the figure in a left column at natural proportions and the text in the right column, the linked title leading with the post's resolved title icon, the dated meta line, the description, and the large "Leer entrada" icon button linking the post.

#### Scenario: The same row structure
- **WHEN** the latest row renders beside the featured row
- **THEN** both rows mirror each other's structure — figure left, linked title, date, description, and read button right

#### Scenario: The placeholder renders
- **WHEN** the latest post has no featured image
- **THEN** the Ninjas logo fills the latest row's figure, keeping the row structure intact

### Requirement: Edge catalogs keep a single latest row
The latest row SHALL be the posts section's only row when the catalog cannot provide a distinct featured entry: a lone post renders only the latest row with no featured heading and no more-posts list, and an empty catalog keeps the empty-state note with no latest row.

#### Scenario: A lone post renders only the latest row
- **WHEN** a home page renders with a single post in its language
- **THEN** only the latest row renders, with no featured heading, no featured row, and no more-posts list

#### Scenario: The empty state is unchanged
- **WHEN** a home page renders with no posts in its language
- **THEN** the section shows the page-language "no posts published" note and renders no latest row
