{{/* Nome fixo "recall-web": é o nome que a role do Vault espera na ServiceAccount */}}
{{- define "recall-web.name" -}}
recall-web
{{- end -}}

{{- define "recall-web.labels" -}}
app.kubernetes.io/name: {{ include "recall-web.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/version: {{ .Values.image.tag | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version }}
{{- end -}}

{{- define "recall-web.selectorLabels" -}}
app.kubernetes.io/name: {{ include "recall-web.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}
