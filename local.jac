"""The local cluster and registry: a kind cluster and a registry container, both in Docker."""
import json;
import time;

glob CLUSTER: str = "neojac",
     REGISTRY: str = "neojac-registry",
     REGISTRY_PORT: int = 5001,
     KUBECONFIG: str = ".jac/deploy/kubeconfig";

def make_local;
def remove_local;
def clusters -> list[str];
def members -> list[str];
def wake(shell: Shell);
def on_network(inspected: str) -> bool;
