graph layers {
    svc | deploy;
}

graph spaces {
    space api: native { svc; }
    space deploy: native { entry deploy; }

    app web { run api; }
    app deploy { run deploy; }
}
