# neojac-deploy

Puts a [neojac](https://github.com/jaseci-labs/neojac) app on Kubernetes with one command:

```sh
neojac run deploy -- up prod
```

It builds the app for the cluster's processor, makes an image, pushes it to your registry, applies it to
the cluster, and waits until the app runs. If the app does not start, it says why.

> [!NOTE]
> **Status: new, version 0.1.** It has been tested [as below](#what-has-been-tested), on a local kind
> cluster and not yet on a cloud one. It runs **one pod** of an app.
>
> This is a community project. It is not part of neojac.

## How it works

![An animation of a deploy: neojac builds your app into a program, Docker makes an image of it and pushes it to the registry, kubectl applies the Kubernetes objects to the cluster, and the pod pulls the image, gets its Secret and its volume, and runs. A browser then reaches it through the Service.](docs/images/how-it-works.gif)

| Step | What runs | What comes out |
|---|---|---|
| 1. Build | `neojac build` | One Linux program, for the processor of the cluster's nodes |
| 2. Image | `docker build` | Ubuntu, CA certificates and the program. Nothing else of the project goes in |
| 3. Push | `docker push` | The image in your registry, under a new tag for each deploy |
| 4. Apply | `kubectl apply` | A Deployment, a volume claim and a Service in the cluster |
| 5. Start | `kubectl rollout status` | A pod that has pulled the image, and has its Secret and its volume |
| 6. Ready | nothing more | The command that opens the app from your machine, or the reason it did not start |

The Secret, in amber, is yours to make, once, and only [if your app reads one](#what-your-app-reads). The
tool knows its name and never its values.

## What you need

| Program | For | Needed by |
|---|---|---|
| neojac 0.6.12 or later | Building the app | everything |
| Docker, running | The image and its push | `up`, `local` |
| `kubectl` | The cluster | everything |
| [`kind`](https://kind.sigs.k8s.io) | The local cluster | `local` only |

## Quick start, on your own machine

**1. Add the library and a target to your project's `jac.toml`.** `app` is the app's name in your
`archwire.jac`:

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

**2. Add `deploy.jac` beside it:**

```jac
"""Starts the deploy tool."""
import sys;
import from kubedeploy { main }

with entry {
    sys.exit(main());
}
```

**3. Name it in `archwire.jac`:** the module in `graph layers`, then a space and an app of its own. Your
own app does not change, and does not hold the tool.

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

**4. Install the library and make the local cluster, once each, then deploy:**

```sh
neojac install
neojac run deploy -- local
neojac run deploy -- up local
```

`up` ends by printing the command that opens the app at `http://127.0.0.1:8080`.

[`examples/shop`](examples/shop) is a whole project set up this way. It names the library by `path`, since
both are in this repository. It also reads a Secret, so make that first, as [below](#what-your-app-reads).

## Commands

| `neojac run deploy -- ...` | What it does |
|---|---|
| `up <target>` | Builds, pushes and runs the app. Run it again for each new version |
| `plan <target>` | Writes the Dockerfile and the Kubernetes objects to `.jac/deploy/`, and prints the commands. It changes nothing |
| `down <target>` | Takes the app out of the cluster. Its data stays, and it prints the command that deletes the data too |
| `local` | Makes a kind cluster and a registry in Docker. Run it again after a restart of Docker |
| `local --delete` | Removes both, **with the data in them** |

It ends with 0 when it worked, 1 when a step failed, and 2 when the command was not understood.

## Deploying to a real cluster

```toml
[tool.deploy.prod]
context = "my-cluster"            # a name from `kubectl config get-contexts`
image = "ghcr.io/acme/shop"       # where to push, with no tag
pull_secret = "regcred"           # only for a private registry
```

Then `neojac run deploy -- up prod`. The context is always the one the target names, never kubectl's
current one.

### Credentials

The tool takes no password and stores none. It uses the logins you already have:

| Credential | Where you put it | When |
|---|---|---|
| Pushing to the registry | `docker login ghcr.io` | Once, for a registry that asks |
| Reaching the cluster | Your kubeconfig, with the context the target names | Once |
| The cluster pulling a private image | A pull secret in the namespace, named by `pull_secret` | Once for each namespace |
| What your app reads (API keys and so on) | A Secret in the namespace, named by `secret` | When a value changes |

```sh
kubectl --context my-cluster -n shop create secret docker-registry regcred \
  --docker-server=ghcr.io --docker-username=<user> --docker-password=<token>
```

### What your app reads

Put the values in a file of `NAME=value` lines that git ignores, and make a Secret from it. Each line is
an environment variable of the app.

```sh
kubectl --context my-cluster -n shop create secret generic shop-env --from-env-file=.env.prod
```

```toml
[tool.deploy]
secret = "shop-env"
```

Both commands need the namespace. `up` makes it, or `kubectl --context my-cluster create namespace shop`.

### Rights in the cluster

For a user that is not an administrator:

| In the app's namespace | Verbs |
|---|---|
| `deployments` | get, list, watch, create, patch |
| `services`, `persistentvolumeclaims` | get, create, patch |
| `pods` | list |
| `pods/log` | get |
| `pods/portforward`, and get on `pods` and `services` | create: only to open the app from your machine |
| `deployments`, `services` | get, list, watch, delete: only for `down` |

Without the right to list `nodes`, set `platform`. Without the right to create a `namespace`, it must
exist already.

## Settings

Those in `[tool.deploy]` are for every target, and those in `[tool.deploy.<target>]` win.

| Setting | Default | What it is |
|---|---|---|
| `app` | needed | The app's name in `archwire.jac` |
| `image` | needed | The image's name with its registry, and no tag: each deploy makes a tag from the time |
| `context` | needed | The kubectl context |
| `kubeconfig` | kubectl's own | A kubeconfig file |
| `namespace` | the project's name | Where the app goes. Two projects must not share one if their apps have the same name |
| `platform` | read from the nodes | `linux-x86_64` or `linux-aarch64` |
| `storage` | `1Gi` | The size of the volume the app's data is kept on |
| `secret` | none | A Secret whose values the app gets as environment variables |
| `pull_secret` | none | The Secret the cluster pulls the image with |

## What it makes

| In the cluster | Why |
|---|---|
| A Deployment of one pod | Runs the app as user 1000, with no Kubernetes token. The old pod stops before the new one starts, because both use one volume |
| A volume claim, `<app>-data` | Keeps the app's data over restarts, new versions and `down` |
| A Service, port 80 | The app's address inside the cluster |

Each has the label `app.kubernetes.io/managed-by: neojac-deploy`. A Deployment or Service of the same name
without it is never changed.

## What it does not do yet

- **More than one pod.** The app's data is on one volume. For several pods see
  [neojac-postgres](https://github.com/MusabMahmoodh/neojac-postgres) and
  [neojac-kubernetes](https://github.com/MusabMahmoodh/neojac-kubernetes).
- **A deploy without a pause.** Each one stops the app for a few seconds, and a call in progress is cut.
- **A public address or HTTPS.** Add an Ingress that points at the Service.
- **A health check beyond the port.** The pod is ready once the app takes connections.
- **An app with a Python part, from a Mac.** neojac can't build one for Linux there (E5090). Run the
  deploy on Linux, for example in CI.

## When something goes wrong

| It says | Do |
|---|---|
| `there is no kubeconfig at .jac/deploy/kubeconfig` | `neojac run deploy -- local` |
| `the cluster of context 'kind-neojac' does not answer` | `neojac run deploy -- local` starts it again |
| `docker could not push to ...` | `docker login` with the registry it names |
| `the cluster can't pull ...` | Make a pull secret, and name it in `pull_secret` |
| `the pod is missing something it reads` | Make the Secret, with the command it prints |
| `the app ends as it starts` | Read the app's last lines, printed above it |
| `no node takes the pod` | Often `platform` is not the nodes' own, or the volume can't be made |

When there was a version before, it also prints the command that goes back to it.

## What has been tested

On macOS (Apple Silicon), with neojac 0.6.12 and Kubernetes 1.35 on kind:

| Tested | Result |
|---|---|
| First deploy, a repeat, and a new version | Runs |
| Data after the pod is killed, a new version, `down` then `up`, and a restart of the cluster | Kept |
| An app with pages | Served, and shown by Chrome |
| An app with a Python part, built on Linux | Runs in the image, outside the cluster |
| An x86_64 image | Runs under emulation, outside the cluster |
| A registry with a login, and a pull secret | Works. Without either, says which is missing |
| A user with only the rights above | `up` works. `down` was not tried |
| A missing Secret, a crash at the start, an image that can't be pulled, the wrong processor | Each is named |
| The library installed from git | Works |
| A cloud cluster or registry | **Not tested** |

`neojac test` runs the unit tests.

## License

[MIT](LICENSE)
