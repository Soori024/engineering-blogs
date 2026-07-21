# Contribution Guidelines

Please ensure your pull request adheres to the following guidelines:

- One pull request per add.
- The pull request and commit message should include what was added/removed. It should also include one sentence summary of why you think this blog deserves recognition.
- Please squash related commits for each pull request you submit.
- Use the following format: `Name link summary` e.g. Airbnb http://nerds.airbnb.com/
- For company blogs, make sure that 80% of content is technical (posts about interesting technical challenges, lessons they've learned, etc). No PR, self-promoting posts.
- For individual blogs, as long as posts are mostly technical (80% technical as well), and has a decent number of followers, I'm happy to add them.
- After making changes to the README, run `bundle install` to install the dependencies and then the opml generation script (`./generate_opml.rb`) to update the opml file.

## Blog Validation & Quality Check

The generation script automatically validates every blog entry parsed from
`README.md` before it produces the OPML file. It reports:

- **Errors** (unusable entries): missing blog name, missing URL, or an invalid
  (non-`http`/`https`) URL.
- **Warnings** (likely mistakes): duplicate URLs (detected after normalizing
  scheme, `www.`, and trailing slashes) and duplicate blog names.

Validation never modifies the source data and never blocks generation of the
valid entries — it only surfaces problems so they can be fixed. The check runs
automatically as part of `generate_opml.rb`, and its logic lives in
`lib/blog_validator.rb` with tests in `test/blog_validator_test.rb`.

To run the validation test suite:

```
bundle install
bundle exec rake test
```

## Running the OPML Generation Script with Docker
If you do not have Ruby readily available the following steps can be used to run the OPML generation script with Docker:

```
docker run -it -e LANG=C.UTF-8 --name=blogs ruby:2.5 /bin/bash
git clone https://github.com/<username>/engineering-blogs.git
cd engineering-blogs
gem install bundler
bundle install
ruby generate_opml.rb
docker cp blogs:/engineering-blogs/engineering_blogs.opml .
```
