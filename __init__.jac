"""The command line: reads the command and its target, runs it, and says what went wrong."""
import os;
import sys;

glob USAGE: str = """Deploys an app of this project to Kubernetes.

Usage: neojac run deploy -- up <target>       Build the app, push its image, run it
       neojac run deploy -- plan <target>     Write the files and print the commands, and change nothing
       neojac run deploy -- down <target>     Take the app out of the cluster, and keep its data
       neojac run deploy -- local             Make a cluster and a registry in Docker, on this machine
       neojac run deploy -- local --delete    Remove both, with the data in them

A target is a table of jac.toml: `up prod` reads [tool.deploy.prod] over [tool.deploy].""";

def main(args: list[str] | None = None) -> int;
def command(words: list[str]) -> int;
