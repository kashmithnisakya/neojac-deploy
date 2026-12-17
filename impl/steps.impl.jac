impl own_neojac -> str {
    given = os.environ.get("NEOJAC", "");
    if given != "" and os.path.isfile(given) {
        return given;
    }
    need("neojac", "build the app");
    return "neojac";
}

impl last_line(text: str) -> str {
    lines = [line for line in text.splitlines() if line.strip() != ""];
    return lines[-1].strip() if len(lines) > 0 else "no answer";
}

impl check_cluster(target: Target) {
    need("kubectl", "talk to the cluster");
    if target.kubeconfig != "" and not os.path.exists(target.kubeconfig) {
        raise DeployError(
            f"there is no kubeconfig at {target.kubeconfig}: for the local cluster, "
                + "`neojac run deploy -- local` makes it",
        );
    }
    listing = ["kubectl", "config", "get-contexts", "-o", "name"];
    if target.kubeconfig != "" {
        listing += ["--kubeconfig", target.kubeconfig];
    }
    if target.context not in ask(listing).out.splitlines() {
        raise DeployError(
            f"kubectl has no context '{target.context}': `kubectl config get-contexts` lists them"
        );
    }
    version = ask(
        target.kubectl(spaced=False) + ["--request-timeout=20s", "get", "--raw", "/version"]
    );
    if version.code != 0 {
        fix = "";
        if target.registry() == f"localhost:{REGISTRY_PORT}" {
            fix = "\nIf it is the local cluster, `neojac run deploy -- local` starts it again";
        }
        raise DeployError(
            f"the cluster of context '{target.context}' does not answer: "
            f"{last_line(version.err)}{fix}",
        );
    }
}

impl platform_of(archs: str) -> str {
    seen = sorted(set(archs.split()));
    known = [name for (name, arch) in PLATFORMS.items() if seen == [arch]];
    return known[0] if len(known) == 1 else "";
}

impl platform_for(target: Target) -> str {
    if target.platform != "" {
        return target.platform;
    }
    nodes = ask(
        target.kubectl(spaced=False) + [
            "--request-timeout=20s",
            "get",
            "nodes",
            "-o",
            "jsonpath={.items[*].status.nodeInfo.architecture}",
        ],
    );
    if nodes.code != 0 {
        raise DeployError(
            "the cluster's nodes can't be read, so set `platform` to linux-x86_64 or "
            "linux-aarch64: "
                + last_line(nodes.err),
        );
    }
    platform = platform_of(nodes.out);
    if platform == "" {
        raise DeployError(
            f"the cluster's nodes are '{nodes.out}': set `platform` to linux-x86_64 or "
            f"linux-aarch64",
        );
    }
    return platform;
}

impl existing(target: Target, kind: str) -> bool {
    found = ask(
        target.kubectl() + ["get", kind, target.label(), "--ignore-not-found", "-o", "json"]
    );
    if found.code != 0 {
        raise DeployError(f"the cluster refused to show the {kind}: {last_line(found.err)}");
    }
    if found.out == "" {
        return False;
    }
    held: dict[str, any] = json.loads(found.out);
    labels: any = held["metadata"].get("labels", None) or {};
    if labels.get("app.kubernetes.io/managed-by", "") != MANAGED_BY {
        raise DeployError(
            f"the namespace {target.namespace} has a {kind} '{target.label()}' that neojac-deploy "
                + "did not make, and it is left alone: choose another namespace",
        );
    }
    return True;
}

impl artifact_of(printed: str, app: str, platform: str) -> str {
    path = last_line(printed);
    parent = os.path.dirname(path);
    if os.path.basename(parent) == f"{app}-{platform}" {
        return parent;
    }
    return path;
}

impl place_artifact(found: str, app: str, there: str) {
    if os.path.isdir(found) {
        shutil.copytree(found, there, symlinks=True);
    } elif os.path.isfile(found) {
        os.makedirs(there);
        shutil.copy2(found, os.path.join(there, app));
    } else {
        raise DeployError(f"neojac build printed no program: {found}");
    }
    if not os.path.isfile(os.path.join(there, app)) {
        raise DeployError(f"what neojac built holds no program '{app}': {found}");
    }
}

impl bring_up(target: Target, dry: bool) {
    shell = Shell(dry=dry);
    neojac = own_neojac();
    need("docker", "build the image");
    if not dry and ask(["docker", "info"]).code != 0 {
        raise DeployError("Docker is not running: start it, and run this again");
    }
    check_cluster(target);
    before = existing(target, "deployment");
    existing(target, "service");
    platform = platform_for(target);
    image = f"{target.image}:{time.strftime('%Y%m%d-%H%M%S', time.gmtime())}";
    shell.say(
        f"{target.app} to {target.context}, namespace {target.namespace}, for {platform}"
            + (". A plan: nothing below is run" if dry else ""),
    );
    shell.step("[1/5] Build the program");
    printed = shell.take(
        [neojac, "build", target.app, "--target", platform, "--release"],
        "neojac could not build the app: its message is above",
    );
    context = os.path.join(WORK, "image");
    shutil.rmtree(context, ignore_errors=True);
    os.makedirs(context);
    with open(os.path.join(context, "Dockerfile"), "w", encoding="utf-8") as f {
        f.write(dockerfile(target.app));
    }
    manifest_path = os.path.join(WORK, "app.json");
    with open(manifest_path, "w", encoding="utf-8") as f {
        f.write(manifest_text(target, image, platform));
    }
    if not dry {
        place_artifact(
            artifact_of(printed, target.app, platform), target.app, os.path.join(context, "app")
        );
    }
    shell.step("[2/5] Build the image");
    shell.run(
        ["docker", "build", "--platform", f"linux/{PLATFORMS[platform]}", "-t", image, context],
        "docker could not build the image: its message is above",
    );
    shell.step("[3/5] Push the image");
    shell.run(
        ["docker", "push", image],
        f"docker could not push to {target.registry()}. If it asks for a login: "
            + f"`docker login {target.registry()}`",
    );
    shell.step("[4/5] Apply to the cluster");
    space = ask(
        target.kubectl(spaced=False) + [
            "get",
            "namespace",
            target.namespace,
            "--ignore-not-found",
            "-o",
            "name",
        ],
    );
    if space.code != 0 {
        shell.say(f"  Namespaces can't be read with these rights: {target.namespace} must exist");
    } elif space.out == "" {
        shell.run(
            target.kubectl(spaced=False) + ["create", "namespace", target.namespace],
            f"the namespace {target.namespace} could not be made",
        );
    }
    shell.run(
        target.kubectl() + ["apply", "-f", manifest_path],
        "the cluster refused the app: its message is above",
    );
    shell.step("[5/5] Wait until it runs");
    shell.show(target.kubectl() + ["rollout", "status", f"deployment/{target.label()}"]);
    if not dry {
        try {
            wait_for(target, image, shell);
        } except DeployError as e {
            back = " ".join(target.kubectl() + ["rollout", "undo", f"deployment/{target.label()}"]);
            raise DeployError(
                f"{e}" + (f"\nTo go back to the version before: {back}" if before else "")
            );
        }
        shell.say(f"  {target.app} is running");
    }
    shell.say("\nTo open it at http://127.0.0.1:8080 :");
    shell.show(target.kubectl() + ["port-forward", f"service/{target.label()}", "8080:80"]);
}

impl wait_for(target: Target, image: str, shell: Shell) {
    end = time.monotonic() + WAIT_SECONDS;
    seen = Trouble();
    while time.monotonic() < end {
        done = ask(
            target.kubectl() + ["rollout", "status", f"deployment/{target.label()}", "--timeout=8s"]
        );
        if done.code == 0 {
            return;
        }
        pods = ask(
            target.kubectl() + [
                "get",
                "pods",
                "-l",
                f"app.kubernetes.io/name={target.label()}",
                "-o",
                "json",
            ],
        );
        now = trouble_of(pods.out, image);
        if now.reason != "" and now.reason != seen.reason {
            shell.say(f"  waiting: {now.reason}");
        } elif now.reason in STUCK {
            seen = now;
            break;
        }
        seen = now;
        time.sleep(1.0);
    }
    if seen.pod != "" {
        logs = ask(target.kubectl() + ["logs", seen.pod, "--tail=30"]);
        if logs.out == "" {
            logs = ask(target.kubectl() + ["logs", seen.pod, "--tail=30", "--previous"]);
        }
        if logs.code == 0 and logs.out != "" {
            shell.say(f"  The last lines of {seen.pod}:\n{logs.out}");
        }
    }
    raise DeployError(advice(seen, target, image));
}

impl trouble_of(pods: str, image: str) -> Trouble {
    try {
        listed: any = json.loads(pods);
    } except ValueError {
        return Trouble();
    }
    found = Trouble();
    for pod in listed.get("items", None) or [] {
        boxes: any = pod["spec"]["containers"];
        if boxes[0]["image"] != image {
            continue;
        }
        found.pod = str(pod["metadata"]["name"]);
        status: any = pod.get("status", None) or {};
        for cond in status.get("conditions", None) or [] {
            if cond["type"] == "PodScheduled" and cond["status"] == "False" {
                found.reason = "Unschedulable";
                found.said = str(cond.get("message", ""));
            }
        }
        for box in status.get("containerStatuses", None) or [] {
            waits: any = (box.get("state", None) or {}).get("waiting", None);
            if waits is not None {
                found.reason = str(waits.get("reason", ""));
                found.said = str(waits.get("message", ""));
            }
        }
    }
    return found;
}

impl advice(trouble: Trouble, target: Target, image: str) -> str {
    said = f": {trouble.said}" if trouble.said != "" else "";
    if trouble.reason in ("ErrImagePull", "ImagePullBackOff") {
        fix = "If the registry is private, make a pull secret and name it in `pull_secret`";
        if target.registry() == f"localhost:{REGISTRY_PORT}" {
            fix = "For the local registry, `neojac run deploy -- local` repairs the way to it";
        }
        return f"the cluster can't pull {image}{said}\n{fix}";
    }
    if trouble.reason == "CreateContainerConfigError" {
        make = " ".join(
            target.kubectl() + [
                "create",
                "secret",
                "generic",
                target.secret or "<name>",
                "--from-env-file=<file>",
            ],
        );
        return f"the pod is missing something it reads{said}\n"
            f"To make a Secret from a file of NAME=value lines: "
            + make;
    }
    if trouble.reason == "CrashLoopBackOff" {
        return "the app ends as it starts. What it said is above";
    }
    if trouble.reason == "Unschedulable" {
        return f"no node takes the pod{said}";
    }
    if trouble.reason != "" {
        return f"the app did not start, {trouble.reason}{said}";
    }
    return f"the app was not ready after {int(WAIT_SECONDS)} seconds";
}

impl bring_down(target: Target) {
    check_cluster(target);
    shell = Shell();
    shell.run(
        target.kubectl() + [
            "delete",
            "deployment,service",
            "-l",
            f"app.kubernetes.io/name={target.label()},app.kubernetes.io/managed-by={MANAGED_BY}",
        ],
        "the cluster refused to delete the app: its message is above",
    );
    claim = ask(
        target.kubectl() + [
            "get",
            "persistentvolumeclaim",
            f"{target.label()}-data",
            "--ignore-not-found",
            "-o",
            "name",
        ],
    );
    if claim.code == 0 and claim.out != "" {
        shell.say(
            f"Its data is kept in the volume claim {target.label()}-data of the namespace "
                + f"{target.namespace}. To delete it too: "
                + " ".join(target.kubectl() + ["delete", claim.out]),
        );
    }
}
