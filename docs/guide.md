# Guide

The details behind the [README](../README.md).

- [What a deploy does](#what-a-deploy-does)
- [Credentials](#credentials)
- [What your app reads](#what-your-app-reads)
- [Rights in the cluster](#rights-in-the-cluster)
- [Settings](#settings)
- [What it makes](#what-it-makes)
- [What it does not do yet](#what-it-does-not-do-yet)
- [When something goes wrong](#when-something-goes-wrong)
- [What has been tested](#what-has-been-tested)

## What a deploy does

| Step | What runs | What comes out |
|---|---|---|
| 1. Build | `neojac build` | One Linux program, for the processor of the cluster's nodes |
| 2. Image | `docker build` | Ubuntu, CA certificates and the program. Nothing else of the project goes in |
| 3. Push | `docker push` | The image in your registry, under a new tag for each deploy |
| 4. Apply | `kubectl apply` | A Deployment, a volume claim and a Service in the cluster |
| 5. Start | `kubectl rollout status` | A pod that has pulled the image, and has its Secret and its volume |
| 6. Ready | nothing more | The command that opens the app from your machine, or the reason it did not start |

You make the Secret yourself, once, and only [if your app reads one](#what-your-app-reads). The tool knows its
name and never its values.

The context is always the one the target names, never kubectl's current one. The tool ends with 0 when it
worked, 1 when a step failed, and 2 when the command was not understood. `plan` writes its files to
`.jac/deploy/`.

## Credentials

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

Then name it in the target: `pull_secret = "regcred"`.

## What your app reads

Put the values in a file of `NAME=value` lines that git ignores, and make a Secret from it. Each line is
an environment variable of the app.

```sh
kubectl --context my-cluster -n shop create secret generic shop-env --from-env-file=.env.prod
```

```toml
[tool.deploy]
secret = "shop-env"
```

A Secret needs the namespace to exist. `up` makes it, or `kubectl --context my-cluster create namespace shop`.

## Rights in the cluster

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

`neojac test` runs the unit tests. To try a change to the library on the sample app, set
`kubedeploy = { path = "../.." }` in `examples/shop/jac.toml`.
