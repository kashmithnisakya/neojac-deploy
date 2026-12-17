# neojac-deploy

Puts a [neojac](https://github.com/jaseci-labs/neojac) app on Kubernetes with one command.

![An animation of a deploy: neojac builds your app into a program, Docker makes an image of it and pushes it to the registry, kubectl applies the Kubernetes objects to the cluster, and the pod pulls the image, gets its Secret and its volume, and runs. A browser then reaches it through the Service.](docs/images/how-it-works.gif)

> **New, version 0.1.** It runs one pod of an app. Tested on a local cluster, not yet on a cloud one.
> A community project, not part of neojac.

## Quick start

You need neojac 0.6.12 or later, Docker and `kubectl`, and [`kind`](https://kind.sigs.k8s.io) for the local
cluster.

**1. `jac.toml`**

```toml
[packages]
kubedeploy = { git = "https://github.com/kashmithnisakya/neojac-deploy", rev = "v0.1.0" }

[tool.deploy]
app = "web"

[tool.deploy.local]
context = "kind-neojac"
kubeconfig = ".jac/deploy/kubeconfig"
image = "localhost:5001/shop"
```

**2. `deploy.jac`**

```jac
"""Starts the deploy tool."""
import sys;
import from kubedeploy { main }

with entry {
    sys.exit(main());
}
```

**3. `archwire.jac`**: add `deploy` beside your own app.

```jac
graph layers {
    svc | deploy;
}

graph spaces {
    space api: native { svc; }
    space deploy: native { entry deploy; }

    app web { run api; }
    app deploy { run deploy; }
}
```

**4. Run it**

```sh
neojac install
neojac run deploy -- local       # once: a cluster and a registry in Docker
neojac run deploy -- up local    # ends with the command that opens the app
```

The whole project is in [`examples/shop`](examples/shop).

## Commands

| `neojac run deploy -- ...` | |
|---|---|
| `up <target>` | Build, push and run the app |
| `plan <target>` | Show what `up` would do, and change nothing |
| `down <target>` | Take the app out, and keep its data |
| `local` | Make or restart the local cluster and registry |
| `local --delete` | Remove both, **with their data** |

## A real cluster

```toml
[tool.deploy.prod]
context = "my-cluster"            # from `kubectl config get-contexts`
image = "ghcr.io/acme/shop"       # your registry, with no tag
```

```sh
docker login ghcr.io
neojac run deploy -- up prod
```

## More

The [guide](docs/guide.md) has the settings, private images, API keys, cluster rights, limits and fixes for
common errors.

[MIT](LICENSE)
