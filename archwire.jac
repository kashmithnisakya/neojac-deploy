graph layers {
    __init__ | steps | local | shell | manifests | config;
}

graph import {
    config ++> __init__ { DeployError, read_target }
    config ++> steps { DeployError, MANAGED_BY, PLATFORMS, Target }
    config ++> local { DeployError }
    config ++> shell { DeployError }
    config ++> manifests { MANAGED_BY, PLATFORMS, Target }
    shell ++> steps { Shell, ask, need }
    shell ++> local { Shell, ask, need }
    manifests ++> steps { dockerfile, manifest_text }
    local ++> steps { REGISTRY_PORT }
    steps ++> __init__ { bring_down, bring_up }
    local ++> __init__ { make_local, remove_local }
}
