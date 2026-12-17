def a_target(secret: str = "", pull_secret: str = "") -> Target {
    return Target(
        name="prod",
        app="my_web",
        image="ghcr.io/acme/shop",
        context="prod",
        namespace="shop",
        secret=secret,
        pull_secret=pull_secret,
    );
}

def part(made: dict[str, any], kind: str) -> dict[str, any] {
    for item in made["items"] {
        if item["kind"] == kind {
            return item;
        }
    }
    raise KeyError(kind);
}

test "the pod runs the image, reachable, with its data on the volume" {
    made = manifest(a_target(), "ghcr.io/acme/shop:7", "linux-aarch64");
    spec: dict[str, any] = part(made, "Deployment")["spec"];
    assert (spec["replicas"], spec["strategy"]["type"]) == (1, "Recreate");
    pod: dict[str, any] = spec["template"]["spec"];
    assert pod["nodeSelector"] == {"kubernetes.io/arch": "arm64"};
    assert pod["automountServiceAccountToken"] == False;
    box: dict[str, any] = pod["containers"][0];
    assert box["image"] == "ghcr.io/acme/shop:7";
    assert box["env"] == [
        {"name": "JAC_MY_WEB_LISTEN", "value": "0.0.0.0:8000"},
        {"name": "JAC_MY_WEB_DATA", "value": "/data"},
    ];
    claim: str = pod["volumes"][0]["persistentVolumeClaim"]["claimName"];
    assert claim == "my-web-data" == part(made, "PersistentVolumeClaim")["metadata"]["name"];
    assert box["volumeMounts"][0]["mountPath"] == "/data";
}

test "the service and the deployment pick the same pods" {
    made = manifest(a_target(), "i:1", "linux-x86_64");
    deployed: dict[str, any] = part(made, "Deployment")["spec"];
    picked: any = part(made, "Service")["spec"]["selector"];
    assert picked == deployed["selector"]["matchLabels"];
    for (key, value) in picked.items() {
        assert deployed["template"]["metadata"]["labels"][key] == value;
    }
}

test "secrets are named only when they are given" {
    bare: dict[str, any] = part(manifest(a_target(), "i:1", "linux-x86_64"), "Deployment");
    assert "envFrom" not in bare["spec"]["template"]["spec"]["containers"][0];
    assert "imagePullSecrets" not in bare["spec"]["template"]["spec"];
    full: dict[str, any] = part(
        manifest(a_target("shop-env", "regcred"), "i:1", "linux-x86_64"), "Deployment"
    );
    pod: dict[str, any] = full["spec"]["template"]["spec"];
    assert pod["containers"][0]["envFrom"] == [{"secretRef": {"name": "shop-env"}}];
    assert pod["imagePullSecrets"] == [{"name": "regcred"}];
}

test "everything made is marked as this tool's" {
    made = manifest(a_target(), "i:1", "linux-x86_64");
    for item in made["items"] {
        assert item["metadata"]["labels"]["app.kubernetes.io/managed-by"] == "neojac-deploy";
    }
}

test "the text is JSON, and the Dockerfile starts the app" {
    again: any = json.loads(manifest_text(a_target(), "i:1", "linux-x86_64"));
    assert again["kind"] == "List";
    assert 'ENTRYPOINT ["/opt/app/my_web"]' in dockerfile("my_web");
}
