impl dockerfile(app: str) -> str {
    return f"""FROM ubuntu:24.04
RUN apt-get update \\
    && apt-get install -y --no-install-recommends ca-certificates \\
    && rm -rf /var/lib/apt/lists/*
COPY app/ /opt/app/
USER 1000:1000
EXPOSE {PORT}
ENTRYPOINT ["/opt/app/{app}"]
""";
}

impl variable(app: str, what: str) -> str {
    return "JAC_" + re.sub(r"[^A-Z0-9]", "_", app.upper()) + "_" + what;
}

impl manifest(target: Target, image: str, platform: str) -> dict[str, any] {
    name = target.label();
    data = name + "-data";
    picked: dict[str, any] = {"app.kubernetes.io/name": name};
    labels: dict[str, any] = {
        "app.kubernetes.io/name": name,
        "app.kubernetes.io/managed-by": MANAGED_BY,
    };
    box: dict[str, any] = {
        "name": name,
        "image": image,
        "ports": [{"name": "http", "containerPort": PORT}],
        "env": [
            {"name": variable(target.app, "LISTEN"), "value": f"0.0.0.0:{PORT}"},
            {"name": variable(target.app, "DATA"), "value": "/data"},
        ],
        "readinessProbe": {"tcpSocket": {"port": "http"}, "periodSeconds": 2},
        "securityContext": {"allowPrivilegeEscalation": False},
        "volumeMounts": [{"name": "data", "mountPath": "/data"}],
    };
    if target.secret != "" {
        box["envFrom"] = [{"secretRef": {"name": target.secret}}];
    }
    pod: dict[str, any] = {
        "automountServiceAccountToken": False,
        "nodeSelector": {"kubernetes.io/arch": PLATFORMS[platform]},
        "securityContext": {
            "runAsNonRoot": True,
            "runAsUser": 1000,
            "runAsGroup": 1000,
            "fsGroup": 1000,
        },
        "containers": [box],
        "volumes": [{"name": "data", "persistentVolumeClaim": {"claimName": data}}],
    };
    if target.pull_secret != "" {
        pod["imagePullSecrets"] = [{"name": target.pull_secret}];
    }
    return {
        "apiVersion": "v1",
        "kind": "List",
        "items": [
            {
                "apiVersion": "v1",
                "kind": "PersistentVolumeClaim",
                "metadata": {"name": data, "labels": labels},
                "spec": {
                    "accessModes": ["ReadWriteOnce"],
                    "resources": {"requests": {"storage": target.storage}},
                },
            },
            {
                "apiVersion": "apps/v1",
                "kind": "Deployment",
                "metadata": {"name": name, "labels": labels},
                "spec": {
                    "replicas": 1,
                    "strategy": {"type": "Recreate"},
                    "selector": {"matchLabels": picked},
                    "template": {"metadata": {"labels": labels}, "spec": pod},
                },
            },
            {
                "apiVersion": "v1",
                "kind": "Service",
                "metadata": {"name": name, "labels": labels},
                "spec": {
                    "selector": picked,
                    "ports": [{"name": "http", "port": 80, "targetPort": "http"}],
                },
            },
        ],
    };
}

impl manifest_text(target: Target, image: str, platform: str) -> str {
    return json.dumps(manifest(target, image, platform), indent=2) + "\n";
}
