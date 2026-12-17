impl Target.label -> str {
    return kube_name(self.app);
}

impl Target.registry -> str {
    first = self.image.split("/")[0];
    if "/" in self.image and ("." in first or ":" in first or first == "localhost") {
        return first;
    }
    return "docker.io";
}

impl Target.kubectl(spaced: bool = True) -> list[str] {
    args = ["kubectl"];
    if self.kubeconfig != "" {
        args += ["--kubeconfig", self.kubeconfig];
    }
    args += ["--context", self.context];
    if spaced {
        args += ["-n", self.namespace];
    }
    return args;
}

impl read_target(text: str, name: str) -> Target {
    try {
        conf: dict[str, any] = tomllib.loads(text);
    } except tomllib.TOMLDecodeError as e {
        raise DeployError(f"jac.toml can't be read: {e}");
    }
    tool: any = conf.get("tool", {});
    table: any = tool.get("deploy", None) if isinstance(tool, dict) else None;
    if not isinstance(table, dict) {
        raise DeployError("jac.toml has no [tool.deploy] table: the README shows one");
    }
    names: list[str] = [];
    settings: dict[str, str] = {};
    for (key, value) in table.items() {
        if isinstance(value, dict) {
            names.append(str(key));
        }
    }
    said = ", ".join(sorted(names)) if len(names) > 0 else "none yet, so add [tool.deploy.local]";
    if name == "" {
        raise DeployError(f"name the target to deploy to: jac.toml has {said}");
    }
    if name not in names {
        raise DeployError(f"jac.toml has no target [tool.deploy.{name}]: it has {said}");
    }
    for (place, held) in [("tool.deploy", table), (f"tool.deploy.{name}", table[name])] {
        for (key, value) in held.items() {
            if isinstance(value, dict) and place == "tool.deploy" {
                continue;
            }
            if key not in KEYS {
                raise DeployError(f"[{place}] has no setting '{key}': it takes {', '.join(KEYS)}");
            }
            if not isinstance(value, str) {
                raise DeployError(f"[{place}] {key} must be text in quotes");
            }
            settings[str(key)] = str(value);
        }
    }
    project: any = conf.get("project", {});
    titled: any = project.get("name", "") if isinstance(project, dict) else "";
    return checked(settings, name, str(titled));
}

impl checked(settings: dict[str, str], name: str, project: str) -> Target {
    for key in ["app", "image", "context"] {
        if settings.get(key, "") == "" {
            raise DeployError(
                f"the target '{name}' has no `{key}`: write it in [tool.deploy.{name}] or "
                f"[tool.deploy]",
            );
        }
    }
    image = settings["image"];
    if ":" in image.split("/")[-1] or "@" in image {
        raise DeployError(f"image '{image}' names a tag: leave it out, each deploy makes its own");
    }
    if image != image.lower() or " " in image {
        raise DeployError(f"image '{image}' must be in lower case, with no space");
    }
    platform = settings.get("platform", "");
    if platform != "" and platform not in PLATFORMS {
        raise DeployError(f"platform '{platform}' is not one of {', '.join(PLATFORMS)}");
    }
    storage = settings.get("storage", "1Gi");
    if re.fullmatch(r"[1-9][0-9]*(Mi|Gi|Ti)", storage) is None {
        raise DeployError(f"storage '{storage}' is not a size such as 1Gi or 500Mi");
    }
    namespace = settings.get("namespace", "") or kube_name(project);
    if namespace == "" or namespace != kube_name(namespace) {
        raise DeployError(
            f"namespace '{namespace}' must be a-z, 0-9 and -, and begin with a letter"
        );
    }
    if kube_name(settings["app"]) == "" {
        raise DeployError(f"app '{settings['app']}' has no letter to name its objects by");
    }
    return Target(
        name=name,
        app=settings["app"],
        image=image,
        context=settings["context"],
        namespace=namespace,
        kubeconfig=settings.get("kubeconfig", ""),
        platform=platform,
        storage=storage,
        secret=settings.get("secret", ""),
        pull_secret=settings.get("pull_secret", ""),
    );
}

impl kube_name(word: str) -> str {
    plain = re.sub(r"[^a-z0-9]+", "-", word.lower());
    return re.sub(r"^[^a-z]+", "", plain)[0:50].strip("-");
}
