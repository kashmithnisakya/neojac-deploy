# Changelog

## 0.1.0

- `kubedeploy`, a library that a project runs as an app of its own: `neojac run deploy -- up <target>`
  builds the app, makes its image, pushes it, applies it to a Kubernetes cluster and waits until it runs.
- `plan` writes the files and prints the commands. `down` takes the app out and keeps its data.
- `local` makes a kind cluster and a registry in Docker, starts them again after a restart, and
  `local --delete` removes them.
- A deploy that fails says why: an image that can't be pulled, a missing Secret, an app that ends as it
  starts, a pod no node takes.
