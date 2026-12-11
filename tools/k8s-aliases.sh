# shellcheck shell=bash
# kubectl aliases and helper functions.
#
# Use in the current shell:   source tools/k8s-aliases.sh
# Use in every shell:          echo "source $PWD/tools/k8s-aliases.sh" >> ~/.bashrc   (or ~/.zshrc)
#
# Run "khelp" to list everything defined here.

# --- Completion -------------------------------------------------------------
if command -v kubectl >/dev/null 2>&1; then
  if [ -n "${ZSH_VERSION:-}" ]; then
    # shellcheck disable=SC1090
    source <(kubectl completion zsh)
    compdef k=kubectl 2>/dev/null
  elif [ -n "${BASH_VERSION:-}" ]; then
    # shellcheck disable=SC1090
    source <(kubectl completion bash)
    complete -o default -F __start_kubectl k
  fi
fi

# --- Shortcuts --------------------------------------------------------------
alias k='kubectl'
alias kg='kubectl get'
alias kd='kubectl describe'
alias kdel='kubectl delete'
alias ka='kubectl apply -f'
alias kak='kubectl apply -k'
alias kex='kubectl exec -it'
alias kl='kubectl logs'
alias klf='kubectl logs -f'
alias kgp='kubectl get pods'
alias kgpw='kubectl get pods -o wide'
alias kgpa='kubectl get pods -A'
alias kgd='kubectl get deploy'
alias kgs='kubectl get svc'
alias kgn='kubectl get nodes -o wide'
alias kge='kubectl get events --sort-by=.lastTimestamp'
alias kgall='kubectl get all,cm,secret,pvc,gateway,httproute,ingress'
alias kctx='kubectl config get-contexts'
alias kroll='kubectl rollout status'

# For generators and fast deletes:  k create deploy x --image=nginx $do
export do="--dry-run=client -o yaml"
export now="--grace-period=0 --force"

# --- Functions --------------------------------------------------------------

# kns <namespace>: set the default namespace for the current context (no arg: show it)
kns() {
  if [ -z "${1:-}" ]; then
    kubectl config view --minify -o jsonpath='{..namespace}'; echo
  else
    kubectl config set-context --current --namespace="$1"
  fi
}

# kuse <context>: switch context (no arg: list them)
kuse() {
  if [ -z "${1:-}" ]; then kubectl config get-contexts; else kubectl config use-context "$1"; fi
}

# kwhere: one line saying where kubectl commands will go
kwhere() {
  local ns
  ns=$(kubectl config view --minify -o jsonpath='{..namespace}')
  echo "context: $(kubectl config current-context)  namespace: ${ns:-default}"
}

# ksh <pod> [container]: open a shell, trying bash then sh
ksh() {
  local c=()
  [ -n "${2:-}" ] && c=(-c "$2")
  kubectl exec -it "$1" "${c[@]}" -- sh -c 'command -v bash >/dev/null && exec bash || exec sh'
}

# kdebug: throwaway pod with network tools, deleted on exit
kdebug() {
  kubectl run "netdebug-$RANDOM" --rm -it --restart=Never --image=nicolaka/netshoot -- bash
}

# ksecret <secret> [key]: print decoded secret values
ksecret() {
  if [ -n "${2:-}" ]; then
    kubectl get secret "$1" -o jsonpath="{.data.$2}" | base64 -d; echo
  else
    # shellcheck disable=SC2016  # go-template, not shell
    kubectl get secret "$1" -o go-template='{{range $k,$v := .data}}{{$k}}={{$v | base64decode}}{{"\n"}}{{end}}'
  fi
}

# kbad: pods that are not Running/Succeeded, in all namespaces
kbad() {
  kubectl get pods -A --field-selector=status.phase!=Running,status.phase!=Succeeded
}

# krestarts: pods sorted by restart count (highest last)
krestarts() {
  kubectl get pods -A --sort-by='.status.containerStatuses[0].restartCount' \
    -o custom-columns='NAMESPACE:.metadata.namespace,NAME:.metadata.name,RESTARTS:.status.containerStatuses[0].restartCount,STATUS:.status.phase'
}

# kimages: every distinct image running in the cluster
kimages() {
  kubectl get pods -A -o jsonpath='{range .items[*]}{range .spec.containers[*]}{.image}{"\n"}{end}{end}' | sort | uniq -c | sort -rn
}

# knodepods <node>: pods running on a node
knodepods() {
  kubectl get pods -A -o wide --field-selector "spec.nodeName=$1"
}

# kclean <kind> <name>: print the object as YAML without status/managed fields (ready to copy)
kclean() {
  kubectl get "$1" "$2" -o yaml | sed -e '/^status:/,$d' \
    -e '/^  managedFields:/,/^  [a-zA-Z]/{/^  [a-zA-Z]/!d;/^  managedFields:/d}' \
    -e '/^  \(uid\|resourceVersion\|creationTimestamp\|generation\):/d'
}

# kevents <kind/name>: events for one object
kevents() {
  kubectl events --for "$1"
}

khelp() {
  cat <<'EOF'
Aliases:  k kg kd kdel ka kak kex kl klf kgp kgpw kgpa kgd kgs kgn kge kgall kctx kroll
Vars:     $do (--dry-run=client -o yaml)   $now (--grace-period=0 --force)
kns [ns]              show / set default namespace
kuse [ctx]            list / switch context
kwhere                current context and namespace
ksh <pod> [ctr]       shell into a pod
kdebug                throwaway netshoot pod
ksecret <s> [key]     decoded secret values
kbad                  pods not Running/Succeeded
krestarts             pods by restart count
kimages               images in use, with counts
knodepods <node>      pods on a node
kclean <kind> <name>  YAML without status/managed fields
kevents <kind/name>   events for one object
EOF
}
