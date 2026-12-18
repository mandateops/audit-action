# Releasing

1. Run the repository checks on `main`.
2. Create the `v1` tag on the reviewed commit.
3. Consumers may use `@v1` for readability and should pin the full SHA of the commit referenced by that tag for immutable workflows.

Do not ask consumers to pin a mutable branch. Do not push a tag or create a release until the release has been reviewed.
