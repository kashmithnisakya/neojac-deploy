"""Starts the deploy tool."""
import sys;
import from kubedeploy { main }

with entry {
    sys.exit(main());
}
