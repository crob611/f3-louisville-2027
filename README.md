# F3 challenge stats

One page listing every PAX. Open a name to see their posts and Qs at each location. GitHub Actions rebuilds it hourly from the
[F3 Nation API](https://api.f3nation.com/docs) and publishes it to GitHub Pages. If a run fails,
the last good page stays up.

## Setup

1. Fill in `challenge.yml`. Look up your region's ID with `ruby build.rb --find-region "Your Region"`.
2. Get an API key from <https://admin.f3nation.com/api-keys> (region admins can create one).
3. Push this folder to a public GitHub repo, on the `main` branch.
4. In the repo, under Settings > Secrets and variables > Actions, add the key as `F3_API_KEY`.
5. Under Settings > Pages, set Source to "GitHub Actions".
6. Under Actions, run "Update stats page" once. After that it runs hourly.

Never commit the API key.

## Run it locally

    ruby build.rb --demo        # invented data in dist/demo.html, no key
    F3_API_KEY=... ruby build.rb
    ruby test/stats_test.rb

The real page is written to `dist/index.html`.

## How it counts

- A post is one PAX on one workout's backblast. Planned attendance (HC) is ignored.
- A Q also counts as a post. Co-Qs get Q credit unless `count_co_q` is false.
- Only the PAX listed in `challenge.yml` are shown.
- PAX are matched by name, ignoring case, so two accounts with one name are combined.
- Workouts are grouped into the locations in `challenge.yml`. Anything that fits none of them is "Other",
  which counts as one location. If a new AO or location is added in F3, add its ID there.
- Every run recounts the whole challenge, so late or edited backblasts are picked up.

GitHub pauses scheduled workflows in public repos after 60 days without activity. Pushing any commit resets that.
