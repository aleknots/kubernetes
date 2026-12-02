{{/*
Funções reutilizáveis ("helpers") dos templates.
Tudo entre chaves duplas é Go template: o Helm troca pelos valores na hora de renderizar.
*/}}

{{/* Nome base dos recursos: o nome da release (ex.: web-helm-dev) */}}
{{- define "web-app.fullname" -}}
{{- .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/* Labels padrão recomendadas pelo Kubernetes, aplicadas em todos os recursos */}}
{{- define "web-app.labels" -}}
app.kubernetes.io/name: {{ .Chart.Name }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/version: {{ .Values.image.tag | default .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version }}
{{- end -}}

{{/* Labels que ligam o Service aos Pods (não podem mudar depois de criadas) */}}
{{- define "web-app.selectorLabels" -}}
app.kubernetes.io/name: {{ .Chart.Name }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}
