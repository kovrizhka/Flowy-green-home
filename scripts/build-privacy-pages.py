#!/usr/bin/env python3
"""Build dependency-free GitHub Pages from the two privacy policy sources."""

from html import escape
from pathlib import Path
import re
from string import Template


ROOT = Path(__file__).resolve().parents[1]
DOCS = ROOT / "docs"
LINK = re.compile(r"\[([^\]]+)\]\((https://[^\s)]+|mailto:[^\s)]+)\)")


def inline(text):
    parts = []
    cursor = 0
    for match in LINK.finditer(text):
        parts.append(escape(text[cursor:match.start()]))
        parts.append(f'<a href="{escape(match[2], quote=True)}">{escape(match[1])}</a>')
        cursor = match.end()
    parts.append(escape(text[cursor:]))
    return "".join(parts)


def policy_content(source):
    blocks = source.read_text(encoding="utf-8").strip().split("\n\n")
    if not blocks[0].startswith("# "):
        raise ValueError(f"Missing policy title: {source}")
    date = blocks[1]
    sections = []
    contents = []
    for block in blocks[2:]:
        if block.startswith("## "):
            heading = block[3:]
            section_id = f"section-{len(contents) + 1}"
            if contents:
                sections.append("</section>")
            sections.append(f'<section aria-labelledby="{section_id}">')
            sections.append(f'<h2 id="{section_id}">{escape(heading)}</h2>')
            contents.append(f'<li><a href="#{section_id}">{escape(heading)}</a></li>')
        else:
            if not contents:
                raise ValueError(f"Paragraph outside a policy section: {source}")
            sections.append(f'<p>{inline(" ".join(block.splitlines()))}</p>')
    if contents:
        sections.append("</section>")
    return escape(date), "\n".join(contents), "\n".join(sections)


PAGE = Template('''<!doctype html>
<html lang="$lang">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <meta name="referrer" content="no-referrer">
  <meta name="color-scheme" content="light dark">
  <meta name="description" content="$description">
  <title>$title · Flowy: green home</title>
  <link rel="stylesheet" href="${prefix}assets/policy.css">
  <link rel="icon" type="image/svg+xml" href="${prefix}assets/sprout.svg">
  <link rel="alternate" hreflang="$other_lang" href="$other_url">
</head>
<body>
  <a class="skip-link" href="#main">$skip</a>
  <div class="page">
    <header class="site-header">
      <a class="brand" href="$home" aria-label="Flowy: green home">
        <img src="${prefix}assets/sprout.svg" width="32" height="32" alt="">
        <span>Flowy<span class="brand-subtitle">green home</span></span>
      </a>
      <nav class="languages" aria-label="$language_label">
        <a href="$ru_url" lang="ru"$ru_current>Русский</a>
        <a href="$en_url" lang="en"$en_current>English</a>
      </nav>
    </header>
    <main id="main">
      <header class="policy-header">
        <p class="eyebrow">Flowy: green home</p>
        <h1>$title</h1>
        <p class="description">$description</p>
        <p class="updated">$date</p>
      </header>
      <nav class="contents" aria-label="$contents_label">
        <p class="contents-title">$contents_label</p>
        <ul>$contents</ul>
      </nav>
      <article class="policy" aria-label="$title">
$body
      </article>
    </main>
    <footer class="site-footer">
      <span>Ilya Kovrigin</span>
      <a href="mailto:pivsru@icloud.com">pivsru@icloud.com</a>
    </footer>
  </div>
</body>
</html>
''')


def build():
    for lang in ("ru", "en"):
        russian = lang == "ru"
        target = DOCS / ("index.html" if russian else "en/index.html")
        target.parent.mkdir(parents=True, exist_ok=True)
        date, contents, body = policy_content(ROOT / f"app-store/privacy-policy.{lang}.md")
        values = {
            "lang": lang,
            "title": "Политика конфиденциальности" if russian else "Privacy Policy",
            "description": (
                "Как Flowy хранит записи о растениях, создаёт напоминания и обрабатывает обращения в поддержку."
                if russian else
                "How Flowy stores your plant care records, creates reminders, and handles support inquiries."
            ),
            "prefix": "" if russian else "../",
            "home": "./" if russian else "../",
            "other_lang": "en" if russian else "ru",
            "other_url": "en/" if russian else "../",
            "ru_url": "./" if russian else "../",
            "en_url": "en/" if russian else "./",
            "ru_current": ' aria-current="page"' if russian else "",
            "en_current": "" if russian else ' aria-current="page"',
            "language_label": "Язык страницы" if russian else "Page language",
            "skip": "Перейти к содержанию" if russian else "Skip to content",
            "contents_label": "На этой странице" if russian else "On this page",
            "date": date,
            "contents": contents,
            "body": body,
        }
        target.write_text(PAGE.substitute(values), encoding="utf-8")
        print(target.relative_to(ROOT))
    (DOCS / ".nojekyll").touch()


if __name__ == "__main__":
    build()
