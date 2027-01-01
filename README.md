# Atlas

## Meta

- **State**: production
- **Production**:
  - **URL**: https://atlas.auspic.es/
  - **URL**: https://auspices-atlas-production.herokuapp.com/
- **Host**: https://dashboard.heroku.com/apps/auspices-atlas-production
- **Deploys**: Merged PRs to `auspices/atlas#master` are automatically deployed to production.
- **Stack**: The target is Heroku-26. `app.json` sets the stack for new apps. For the existing app, select **Upgrade Stack** in [Settings](https://dashboard.heroku.com/apps/auspices-atlas-production/settings) before the next deploy. The upgrade takes effect when that build ships.

## Getting Started

Install the Ruby version in `.ruby-version` and start PostgreSQL.

```sh
bundle install
cp .env.sample .env
# Fill out .env
bin/rails db:prepare
bundle exec foreman start -f Procfile.dev
```

Run tests with `bundle exec rspec` and lint with `bundle exec rubocop`.

## API

GraphQL endpoint is located at `https://atlas.auspic.es/graphql`. Point your GraphiQL instance at this to explore the schema.

Registration requires `REGISTRATION_SECRET`. Use the JWT from `register` or `login` as a bearer token to query `me`. Clients should remove selections for `customer` and `services` and calls to the former subscription mutations.

`/` simply returns a status response:

```json
{
  "status": 200,
  "code": "OK"
}
```
