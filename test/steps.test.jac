def pods(image: str, status: str) -> str {
    return '{"items": [{"metadata": {"name": "web-1"}, "spec": {"containers": [{"image": "'
        + image
        + '"}]}, "status": '
        + status
        + "}]}";
}

def a_target -> Target {
    return Target(
        name="prod", app="web", image="ghcr.io/acme/shop", context="prod", namespace="shop"
    );
}

test "the nodes say what to build for" {
    assert platform_of("arm64 arm64") == "linux-aarch64";
    assert platform_of("amd64") == "linux-x86_64";
    assert platform_of("amd64 arm64") == "";
    assert platform_of("") == "";
}

test "the artifact is a program, or the directory around one" {
    assert artifact_of("note\n/p/dist/web-linux-aarch64\n", "web", "linux-aarch64")
        == "/p/dist/web-linux-aarch64";
    assert artifact_of("/p/dist/web-linux-aarch64/web\n", "web", "linux-aarch64")
        == "/p/dist/web-linux-aarch64";
}

test "either kind of artifact is placed the same way" {
    top = os.path.join(os.environ["NEOJAC_TEST_DIR"], "placed");
    shutil.rmtree(top, ignore_errors=True);
    os.makedirs(top);
    one = os.path.join(top, "web-linux-aarch64");
    with open(one, "w") as f {
        f.write("program");
    }
    place_artifact(one, "web", os.path.join(top, "a"));
    assert os.listdir(os.path.join(top, "a")) == ["web"];
    many = os.path.join(top, "dir");
    os.makedirs(os.path.join(many, "pages"));
    with open(os.path.join(many, "web"), "w") as f {
        f.write("program");
    }
    place_artifact(many, "web", os.path.join(top, "b"));
    assert sorted(os.listdir(os.path.join(top, "b"))) == ["pages", "web"];
    try {
        place_artifact(os.path.join(top, "none"), "web", os.path.join(top, "c"));
        assert False, "no error";
    } except DeployError {}
}

test "a pod that can't start says why, and another version's pod is not read" {
    waits = '{"containerStatuses": [{"state": {"waiting": {"reason": "ErrImagePull", "message": '
        '"denied"}}}]}';
    got = trouble_of(pods("i:2", waits), "i:2");
    assert (got.pod, got.reason, got.said) == ("web-1", "ErrImagePull", "denied");
    assert "pull_secret" in advice(got, a_target(), "i:2");
    near = a_target();
    near.image = "localhost:5001/shop";
    assert "deploy -- local" in advice(got, near, "i:2");
    assert trouble_of(pods("i:1", waits), "i:2").reason == "";
    assert trouble_of("", "i:2").reason == "";
    assert trouble_of(pods("i:2", "{}"), "i:2").reason == "";
}

test "a pod no node takes is said so" {
    status = '{"conditions": [{"type": "PodScheduled", "status": "False", "message": "0/1 nodes"}]}';
    got = trouble_of(pods("i:2", status), "i:2");
    assert got.reason == "Unschedulable" and got.reason not in STUCK;
    assert "0/1 nodes" in advice(got, a_target(), "i:2");
}
