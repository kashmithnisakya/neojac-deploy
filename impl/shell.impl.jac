impl Shell.step(text: str) {
    self.say(f"\n{text}");
}

impl Shell.say(text: str) {
    print(text);
    sys.stdout.flush();
}

impl Shell.show(args: list[str]) {
    self.say("  $ " + shlex.join([os.path.basename(args[0])] + args[1:]));
}

impl Shell.run(args: list[str], failed: str) {
    self.show(args);
    if self.dry {
        return;
    }
    if subprocess.run(args).returncode != 0 {
        raise DeployError(failed);
    }
}

impl Shell.take(args: list[str], failed: str) -> str {
    self.show(args);
    if self.dry {
        return "";
    }
    whole: dict[str, str] = dict(os.environ);
    whole["NEOJAC_UPDATE"] = "off";
    done = subprocess.run(args, env=whole, stdout=subprocess.PIPE);
    if done.returncode != 0 {
        raise DeployError(failed);
    }
    return done.stdout.decode("utf-8", "replace");
}

impl ask(args: list[str]) -> Answer {
    done = subprocess.run(args, capture_output=True, stdin=subprocess.DEVNULL);
    return Answer(
        code=done.returncode,
        out=done.stdout.decode("utf-8", "replace").strip(),
        err=done.stderr.decode("utf-8", "replace").strip(),
    );
}

impl need(program: str, why: str) {
    if shutil.which(program) is None {
        raise DeployError(f"`{program}` is not on PATH: it is needed to {why}");
    }
}
