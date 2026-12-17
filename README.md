# Images for pull requests

This branch holds only the screenshots shown in pull requests. It shares no history with `main` and is
never merged into it, so the images stay out of every clone's code.

Put the images of one pull request in a folder named for its branch or number, such as `pr-12/`, and
show one in the description with:

```markdown
![What it shows](https://github.com/kashmithnisakya/neojac-deploy/blob/pr-assets/pr-12/name.png?raw=true)
```

Keep the files for as long as the pull request should show them: deleting one breaks its picture.
Check each image for tokens, addresses and names before pushing it.
