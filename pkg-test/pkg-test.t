the package live test: the installed module is the registry one, and its link is namespaced!
Open greet.t
Check count is 3
Check hello is true
Check greeting is true
Open pkg-registry/registry.db
Keep greet
Check count is 1
Check greet is true
Open installed.json
Check count is 1
Check greet is true
