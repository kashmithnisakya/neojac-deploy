glob GOOD: str = """
[project]
name = "My_Shop"

[tool.deploy]
app = "my_web"
storage = "2Gi"

[tool.deploy.local]
context = "kind-neojac"
kubeconfig = ".jac/deploy/kubeconfig"
image = "localhost:5001/shop"

[tool.deploy.prod]
context = "prod"
image = "ghcr.io/acme/shop"
storage = "10Gi"
platform = "linux-x86_64"
pull_secret = "regcred"
""";

def refusal(text: str, name: str) -> str {
    try {
        read_target(text, name);
    } except DeployError as e {
        return str(e);
    }
    return "";
}

test "a target is laid over the shared settings" {
    t = read_target(GOOD, "prod");
    assert (t.app, t.image, t.context) == ("my_web", "ghcr.io/acme/shop", "prod");
    assert (t.storage, t.platform, t.pull_secret) == ("10Gi", "linux-x86_64", "regcred");
    assert read_target(GOOD, "local").storage == "2Gi";
}

test "the namespace is the project's name unless it is given" {
    assert read_target(GOOD, "local").namespace == "my-shop";
    given = GOOD.replace('app = "my_web"', 'app = "my_web"\nnamespace = "team-a"');
    assert read_target(given, "local").namespace == "team-a";
    assert "must be a-z" in refusal(given.replace("team-a", "Team_A"), "local");
}

test "every kubectl call names its context" {
    local = read_target(GOOD, "local");
    assert local.kubectl() == [
        "kubectl",
        "--kubeconfig",
        ".jac/deploy/kubeconfig",
        "--context",
        "kind-neojac",
        "-n",
        "my-shop",
    ];
    assert read_target(GOOD, "prod").kubectl(spaced=False) == ["kubectl", "--context", "prod"];
}

test "a target that is missing or not named is refused with those there are" {
    assert "it has local, prod" in refusal(GOOD, "staging");
    assert "name the target" in refusal(GOOD, "");
    assert "no [tool.deploy] table" in refusal("[project]\nname = \"x\"\n", "local");
    assert "can't be read" in refusal("[tool.deploy", "local");
}

test "a context is never guessed" {
    assert "has no `context`" in refusal(GOOD.replace('context = "prod"', ""), "prod");
}

test "a password has no place in the settings" {
    said = refusal(
        GOOD.replace('context = "prod"', 'context = "prod"\npassword = "hunter2"'), "prod"
    );
    assert "has no setting 'password'" in said;
    assert "hunter2" not in said;
}

test "a value that can't work is refused before anything runs" {
    assert "names a tag" in refusal(GOOD.replace("acme/shop", "acme/shop:1"), "prod");
    assert "lower case" in refusal(GOOD.replace("acme/shop", "Acme/shop"), "prod");
    assert "is not one of" in refusal(GOOD.replace("linux-x86_64", "windows-x86_64"), "prod");
    assert "is not a size" in refusal(GOOD.replace("10Gi", "10 GB"), "prod");
    assert "must be text" in refusal(GOOD.replace('"10Gi"', "10"), "prod");
}

test "a registry is read from the image" {
    t = read_target(GOOD, "local");
    assert t.registry() == "localhost:5001";
    assert read_target(GOOD, "prod").registry() == "ghcr.io";
    assert read_target(GOOD.replace("ghcr.io/acme", "acme"), "prod").registry() == "docker.io";
}

test "a name becomes one Kubernetes takes" {
    assert [kube_name(w) for w in ["web", "my_web", "_9Web_", "A--b", "9"]] == [
        "web",
        "my-web",
        "web",
        "a-b",
        "",
    ];
}
