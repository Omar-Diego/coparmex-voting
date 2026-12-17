# Repository Rules

- **Language:** Write all code, comments, commit messages, and PR titles/descriptions in **English** (user-facing Spanish translations in `config/locales/es.yml` remain in Spanish).
- **Conventional Commits:** Every commit message and PR title must follow Conventional Commits (`feat:`, `fix:`, `chore:`, `docs:`, `refactor:`, `test:`).
- **Architecture:** Follow [ARCHITECTURE.md](./ARCHITECTURE.md). Keep this repository as a standard Decidim `0.32.3` Rails app (no forks of Decidim core).
- **Public repo security:** Never commit `.env*`, `.rbenv-vars`, `config/*.key`, SMTP credentials, or voter CSV files.
- **Local dev server:** Prefer `bin/rails server -b 0.0.0.0 -p 3000` (or `foreman start -f Procfile.dev`) over `bin/dev` to avoid `decidim:upgrade` regenerating `app/views/static/api/docs`.
