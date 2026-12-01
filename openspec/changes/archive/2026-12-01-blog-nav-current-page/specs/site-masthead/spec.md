# Spec Delta

## MODIFIED Requirements

### Requirement: Navbar links resolve from any page
The navbar SHALL keep its home page section links functional from every page, SHALL mark as the current page exactly the section the rendered page belongs to — the home link on the home pages, the blog link on the blog index and single post pages — and SHALL render its labels in the page's language on the translated homes — "Home" / "Blog" / "About us" / "Projects" / "Books" / "Games" on English, "ホーム" / "ブログ" / "私たちについて" / "プロジェクト" / "書籍" / "ゲーム" on Japanese, "Início" / "Blog" / "Sobre nós" / "Projetos" / "Livros" / "Jogos" on Portuguese — while the default home and every non-home page keep the Spanish labels. Each home's own URL is that page's home-link target: `/` on the Spanish home and the language's route on the translated homes; the blog link keeps `/blog` as its target on every page.

#### Scenario: Section links from a post page
- **WHEN** the navbar is rendered on a single post page — the default or a translated variant
- **THEN** links that target home page sections point at the default home page (for example `/#projects`) instead of in-page anchors
- **AND** the home link does not carry the current-page marker (`aria-current`) while the blog link does

#### Scenario: Section links on the home page
- **WHEN** the navbar is rendered on the Spanish home page
- **THEN** the section links are in-page anchors (for example `#projects`) and the labels read "Inicio", "Blog", "Nosotros", "Proyectos", "Libros", "Juegos"
- **AND** the "Inicio" link carries the current-page marker (`aria-current`) and the blog link does not

#### Scenario: Section links and labels on a translated home page
- **WHEN** the navbar is rendered on a translated home page
- **THEN** the section links are in-page anchors (for example `#projects`) and the labels read in that home's language
- **AND** the home link carries the current-page marker (`aria-current`) and points at that home's own URL (`/en/`, `/ja/`, or `/pt/`), and the blog link does not carry the marker

#### Scenario: Blog link on a blog index page
- **WHEN** the navbar is rendered on a blog index page — the default or a language version, at any page number
- **THEN** the blog link carries the current-page marker (`aria-current`) and the home link does not

#### Scenario: No marker outside the home and blog sections
- **WHEN** the navbar is rendered on a page outside the home and blog sections (the not-found page)
- **THEN** neither the home link nor the blog link carries the current-page marker (`aria-current`)
