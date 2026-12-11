# gitops/

Desired state of everything running in Kubernetes. Argo CD watches this folder
and syncs the cluster to match it. CI updates image tags here; humans never
`kubectl apply` to production by hand.
