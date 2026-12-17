"""The settings under [tool.deploy] in jac.toml: one target's, laid over the shared ones and checked."""
import re;
import tomllib;

glob MANAGED_BY: str = "neojac-deploy",
     PLATFORMS: dict[str, str] = {"linux-aarch64": "arm64", "linux-x86_64": "amd64"},
     KEYS: list[str] = [
         "app",
         "image",
         "context",
         "kubeconfig",
         "namespace",
         "platform",
         "storage",
         "secret",
         "pull_secret",
     ];

obj DeployError(Exception) {}

obj Target {
    has name: str,
        app: str,
        image: str,
        context: str,
        namespace: str,
        kubeconfig: str = "",
        platform: str = "",
        storage: str = "1Gi",
        secret: str = "",
        pull_secret: str = "";

    def label -> str;
    def registry -> str;
    def kubectl(spaced: bool = True) -> list[str];
}

def read_target(text: str, name: str) -> Target;
def checked(settings: dict[str, str], name: str, project: str) -> Target;
def kube_name(word: str) -> str;
