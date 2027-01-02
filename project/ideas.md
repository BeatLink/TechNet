# Ideas

## A deploy reaches the agents container

After a deploy the `agents` container keeps running its old system until it is restarted by hand (`autoStart = false`, `Restart = no`), so a new editor extension or tool does not appear in it. Either the deploy says that the container is out of date, or there is one command that restarts it.
