# otus-app
# Start go app
PORT=80 ADMIN_USER=user ADMIN_PASS=spassword go run main.go

# Access admin panel
curl -i -u user:password  http://url/admin

# Access app
curl -i  http://url/

# Access healthcheck
curl -i http://url/healthz


# Python app with prometheus metrics
app.py

# шпаргалка
- Базовые переменные (удобно экспортировать)
export REL=my-sre
export CHART=chart/sre-app
export NS=default

- Сборка и загрузка образа в kind
# собрать (в корне, где Dockerfile и app.py)
docker build -t sre-app:local .

# при обновлении меняй тег, чтобы kube стянул новый образ
docker tag sre-app:local sre-app:localN   # N меняй (local2/local3/…)

# загрузить в kind
kind load docker-image sre-app:localN --name hw-cluster

- Проверка чарта локально
helm lint $CHART
helm template $REL $CHART -f $CHART/values.yaml > /tmp/render.yaml
kubectl apply -f /tmp/render.yaml --dry-run=client

- Установка/обновление
# первый запуск
helm upgrade --install $REL $CHART -f $CHART/values.yaml

# обновление с новым тегом
helm upgrade $REL $CHART -f $CHART/values.yaml \
  --set image.repository=sre-app \
  --set image.tag=localN \
  --set image.pullPolicy=IfNotPresent

- Доступ и проверки
kubectl get deploy,rs,svc,pods -l app=sre-app -n $NS
kubectl port-forward svc/${REL}-sre-app 8080:80 2>&1 | sed -n '1p' || true
# если имя svc другое:
kubectl port-forward svc/$(kubectl get svc -l app=sre-app -o jsonpath='{.items[0].metadata.name}') 8080:80

# проверки
curl -i http://localhost:8080/health
curl -i http://localhost:8080/metrics

- Логи и диагностика
# логи деплоймента и пода
kubectl logs deploy/$(kubectl get deploy -l app=sre-app -o name) --tail=100
POD=$(kubectl get pod -l app=sre-app -o jsonpath='{.items[0].metadata.name}')
kubectl logs pod/$POD --tail=100
kubectl describe pod/$POD | sed -n '/Events:/,$p'

# быстрая проверка изнутри кластера
kubectl run net --rm -it --image=busybox:1.36 --restart=Never -- sh -c \
 'wget -S -O- http://'"$(kubectl get svc -l app=sre-app -o jsonpath='{.items[0].metadata.name}')"':80/health || true'

 - Helm test
 # шаблон tests/test-connection.yaml должен бить на /health
helm test $REL --logs

- Rollback / История / Чистая переустановка
helm history $REL
helm rollback $REL <REV>     # вернуться на стабильную ревизию

# если нужно начисто
helm uninstall $REL
helm install $REL $CHART -f $CHART/values.yaml

- Cleanup «хвостов» (старые ReplicaSet/поды)
# оставить только активный RS
ACTIVE=$(kubectl get rs -l app=sre-app | awk '$2==1{print $1}')
for rs in $(kubectl get rs -l app=sre-app -o name | grep -v "$ACTIVE"); do
  kubectl scale "$rs" --replicas=0 || true
  kubectl delete "$rs" --ignore-not-found || true
done
kubectl delete pod -l app=sre-app,pod-template-hash!='' --field-selector=status.phase!=Running --ignore-not-found

- Частые ошибки → быстрые фиксы

	ImagePullBackOff → не загрузил образ в kind или не сменил тег:
kind load docker-image sre-app:localN && helm upgrade … --set image.tag=localN
	•	Readiness/Liveness fail → неверный порт/путь:
--set env.PORT=3000 --set readinessProbe.port=3000 --set livenessProbe.port=3000 --set readinessProbe.path=/health --set livenessProbe.path=/health
	•	CrashLoopBackOff с Flask dev → переход на gunicorn, проверка COPY . ., тест docker run … python -c "import app".
	•	helm test 404 → тест бей на /health, а не на /.
# сбока приложения otus-app
podman build -v $PWD/requirements.txt:/app/requirements.txt:z .
