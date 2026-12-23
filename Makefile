.PHONY: up down status watch watch-nats break restore pause-workers resume-workers

up:
	./hack/up.sh

down:
	./hack/down.sh

status:
	./hack/status.sh

watch:
	./hack/watch.sh

watch-nats:
	./hack/watch-nats.sh

pause-workers:
	./hack/pause-workers.sh $(or $(WORKER),notify)

resume-workers:
	./hack/resume-workers.sh $(or $(WORKER),notify)

break:
	./hack/break.sh $(or $(SPOKE),flux-spoke-1)

restore:
	./hack/restore.sh $(or $(SPOKE),flux-spoke-1)
