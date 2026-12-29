(function() {
  "use strict";

  const STATUSES = {
    initialized: "initialized",
    starting: "starting",
    stoping: "stoping",
    paused: "paused",
    running: "running"
  };

  // Why an attempt ended without a conversation: the widget shows one message
  // for the microphone and one for everything else.
  const FAILURES = {
    connection: "connection",
    microphone: "microphone"
  };

  // Any refusal of getUserMedia (denied, no device, device busy, insecure page)
  // is a microphone failure, whatever error the browser chose for it.
  class MicrophoneUnavailableError extends Error {
    constructor(cause) {
      super(cause && cause.message);
      this.name = "MicrophoneUnavailableError";
      this.cause = cause;
    }
  }

  class VoiceAssistantSession {
    constructor(options) {
      this.options = options;
      this.status = STATUSES.initialized;
      this.ended = false;
      this.connectTimer = null;
      this.abortController = new AbortController();
      this.rtcPeerConnection = null;
      this.currentMicrophoneTrack = null;
      this.mediaStream = null;
      this.dataChannel = null;
      this.audioEl = null;
      this.wave = null;
      this.greetingResponseId = null;
      this.urlParams = new URLSearchParams(window.location.search);
    }

    async start() {
      try {
        this.setStatus(STATUSES.starting);

        if (this.urlParams.get("dont_start_voice_session") === "true") {
          setTimeout(() => {
            this.setStatus(STATUSES.running);
            this.setupWave();
          }, 1500);
          return;
        }

        // Run the WebRTC setup (mic capture + offer) and the ephemeral-session
        // request concurrently — they don't depend on each other — to cut the
        // time-to-connect roughly to the slower of the two instead of their sum.
        const results = await Promise.all([this.setupConnection(), this.requestSession()]);

        if (this.ended) return;

        const session = results[1];

        await this.connectToOpenai(session.ephemeral_key, session.model);
      } catch (error) {
        if (this.ended) return;

        console.error("Failed to initialize connection:", error);
        this.fail(this.failureFor(error));
      }
    }

    async setupConnection() {
      this.rtcPeerConnection = new RTCPeerConnection();
      this.rtcPeerConnection.onconnectionstatechange = this.handleConnectionStateChange.bind(this);

      this.audioEl = document.createElement("audio");
      this.audioEl.autoplay = true;

      this.rtcPeerConnection.ontrack = this.handleRtcPeerConnectionTrack.bind(this);

      await this.startAudioRecordingAndAttachToRtcConnection(this.rtcPeerConnection);

      if (this.ended) return;

      // The wait for the connection starts once the microphone is allowed, so
      // time spent on the browser's permission prompt never counts against it.
      this.startConnectTimer();

      this.dataChannel = this.rtcPeerConnection.createDataChannel("oai-events");
      this.dataChannel.addEventListener("message", this.handleRtcDataChannelMessage.bind(this));
      this.dataChannel.onopen = this.handleDataChannelOpen.bind(this);
      this.dataChannel.onclose = this.handleDataChannelClose.bind(this);

      const offer = await this.rtcPeerConnection.createOffer();
      await this.rtcPeerConnection.setLocalDescription(offer);
    }

    requestSession() {
      const payload = { codename: this.options.codename };

      if (this.options.projektPhaseId) {
        payload.consul_projekt_phase_id = this.options.projektPhaseId;
      }

      return App.Ajax.post(this.options.createSessionUrl, payload);
    }

    async connectToOpenai(ephemeralKey, model) {
      const answer = await this.startOpenaiVoiceSession(ephemeralKey, model);

      if (this.ended) return;

      await this.rtcPeerConnection.setRemoteDescription(answer);
    }

    async startOpenaiVoiceSession(ephemeralKey, model) {
      const body = new FormData();
      body.set("sdp", this.rtcPeerConnection.localDescription.sdp);
      body.set("session", JSON.stringify({ type: "realtime", model: model }));

      const sdpResponse = await fetch("https://api.openai.com/v1/realtime/calls", {
        method: "POST",
        body: body,
        headers: {
          Authorization: `Bearer ${ephemeralKey}`
        },
        signal: this.abortController.signal
      });

      if (!sdpResponse.ok) {
        const errorBody = await sdpResponse.text();
        throw new Error(`OpenAI realtime call failed (${sdpResponse.status}): ${errorBody}`);
      }

      return {
        type: "answer",
        sdp: await sdpResponse.text()
      };
    }

    async startAudioRecordingAndAttachToRtcConnection(rtcPeerConnection) {
      this.mediaStream = await this.requestMicrophone();

      // The attempt ended while the browser asked for permission: release the
      // microphone it has just granted.
      if (this.ended) {
        this.stopMicrophone();
        return;
      }

      this.currentMicrophoneTrack = this.mediaStream.getTracks()[0];
      rtcPeerConnection.addTrack(this.currentMicrophoneTrack);
    }

    async requestMicrophone() {
      try {
        return await navigator.mediaDevices.getUserMedia({
          audio: {
            echoCancellation: true,
            noiseSuppression: true,
            autoGainControl: true
          }
        });
      } catch (error) {
        throw new MicrophoneUnavailableError(error);
      }
    }

    pauseToggle() {
      if (this.status === STATUSES.running) {
        if (this.currentMicrophoneTrack) {
          this.currentMicrophoneTrack.enabled = false;
        }
        this.setStatus(STATUSES.paused);
      } else if (this.status === STATUSES.paused) {
        if (this.currentMicrophoneTrack) {
          this.currentMicrophoneTrack.enabled = true;
        }
        this.setStatus(STATUSES.running);
      }
    }

    stop() {
      const doneMessage = {
        type: "response.create",
        response: {
          output_modalities: ["audio"],
          instructions: "Der Nutzer ist fertig. Erstelle jetzt Titel und Beschreibung und antworte ausschließlich auf Deutsch."
        }
      };

      if (this.dataChannel && this.dataChannel.readyState === "open") {
        this.dataChannel.send(JSON.stringify(doneMessage));
      }

      this.endAttempt();
      this.stopRtcConnection();
      this.stopMicrophone();
      this.teardownWave();
    }

    stopMicrophone() {
      if (this.mediaStream) {
        this.mediaStream.getTracks().forEach((track) => { track.stop(); });
      }
    }

    stopRtcConnection() {
      this.setStatus(STATUSES.stoping);

      setTimeout(() => {
        if (this.dataChannel) {
          this.dataChannel.close();
        }

        if (this.rtcPeerConnection) {
          this.rtcPeerConnection.close();
        }

        this.setStatus(STATUSES.initialized);
      }, 100);
    }

    handleDataChannelOpen() {
      if (this.ended) return;

      this.clearConnectTimer();
      this.setStatus(STATUSES.running);
      this.setupWave();
      this.sendGreeting();
    }

    handleDataChannelClose() {
      if (this.ended) return;

      this.handleConnectionLost();
    }

    handleConnectionStateChange() {
      if (this.ended) return;
      if (this.rtcPeerConnection.connectionState !== "failed") return;

      this.handleConnectionLost();
    }

    // Before the conversation ran, a lost connection is a failed attempt with a
    // message; once it ran, the conversation ends quietly.
    handleConnectionLost() {
      if (this.status === STATUSES.starting) {
        this.fail(FAILURES.connection);
        return;
      }

      this.endConnection();
    }

    sendGreeting() {
      this.greetingResponseId = null;
      this.dataChannel.send(JSON.stringify({ type: "response.create" }));
    }

    enableServerVad() {
      if (!this.dataChannel || this.dataChannel.readyState !== "open") { return; }

      this.dataChannel.send(JSON.stringify({
        type: "session.update",
        session: {
          type: "realtime",
          audio: {
            input: {
              turn_detection: {
                type: "server_vad",
                threshold: 0.5,
                prefix_padding_ms: 300,
                silence_duration_ms: 500,
                create_response: true,
                interrupt_response: true
              }
            }
          }
        }
      }));
    }

    handleRtcPeerConnectionTrack(e) {
      const stream = e.streams[0];
      this.audioEl.srcObject = stream;

      if (e.track.kind === "audio") {
        this.animateAudioTrack(stream);
      }
    }

    animateAudioTrack(stream) {
      const audioContext = new (window.AudioContext || window.webkitAudioContext)();
      const source = audioContext.createMediaStreamSource(stream);
      const analyser = audioContext.createAnalyser();

      source.connect(analyser);
      analyser.fftSize = 256;

      const dataArray = new Uint8Array(analyser.frequencyBinCount);

      const animate = () => {
        analyser.getByteTimeDomainData(dataArray);

        let sum = 0;
        for (let i = 0; i < dataArray.length; i++) {
          sum += Math.abs(dataArray[i] - 128);
        }

        if (this.wave) {
          this.wave.setAmplitude(sum / dataArray.length / 8);
        }

        requestAnimationFrame(animate);
      };

      animate();
    }

    handleRtcDataChannelMessage(e) {
      try {
        const message = JSON.parse(e.data);

        if (message.type === "error") {
          console.error("Voice assistant realtime error:", message.error);
        }

        if (message.type === "response.created" && !this.greetingResponseId) {
          this.greetingResponseId = message.response && message.response.id;
        }

        if (this.isGreetingAudioDone(message)) {
          this.greetingResponseId = null;
          this.enableServerVad();
        }

        if (message.response && message.response.status === "failed") {
          console.error("Error in connection:", message.response.status_details.error);
        }

        if (message.type === "response.function_call_arguments.done" && App.AssistantUserResourceForm) {
          App.AssistantUserResourceForm.handleFunctionCall(message);
        }
      } catch (error) {
        console.error("Error parsing WebRTC message:", error);
      }
    }

    isGreetingAudioDone(message) {
      const isAudioDoneEvent =
        message.type === "response.output_audio.done"
        || message.type === "output_audio_buffer.stopped";

      return isAudioDoneEvent
        && this.greetingResponseId
        && message.response_id === this.greetingResponseId;
    }

    setupWave() {
      const container = this.options.vizContainer;

      if (!container) { return; }
      if (typeof SiriWave === "undefined") { return; }

      this.teardownWave();

      this.wave = new SiriWave({
        container: container,
        width: container.clientWidth || 240,
        height: container.clientHeight || 40,
        style: "ios",
        color: this.options.waveColor || "#97d8ff",
        speed: 0.2,
        amplitude: 0.3,
        autostart: true
      });
    }

    teardownWave() {
      if (this.wave) {
        this.wave.stop();
        this.wave = null;
      }

      if (this.options.vizContainer) {
        this.options.vizContainer.innerHTML = "";
      }
    }

    setStatus(newStatus) {
      this.status = newStatus;

      if (this.options.onStatusChange) {
        this.options.onStatusChange(newStatus);
      }
    }

    startConnectTimer() {
      this.connectTimer = setTimeout(() => {
        this.fail(FAILURES.connection);
      }, this.options.connectTimeoutMs);
    }

    clearConnectTimer() {
      clearTimeout(this.connectTimer);
      this.connectTimer = null;
    }

    // Marks the attempt as over, so the steps still running for it (a pending
    // request, a late permission, a channel event) leave the widget alone.
    endAttempt() {
      this.ended = true;
      this.clearConnectTimer();
      this.abortController.abort();
    }

    fail(failure) {
      if (this.ended) return;

      this.endConnection();

      if (this.options.onFailure) {
        this.options.onFailure(failure);
      }
    }

    // Releases the microphone and the connection for good; the widget returns
    // to idle.
    endConnection() {
      this.endAttempt();
      this.cleanupConnection();
      this.teardownWave();
      this.setStatus(STATUSES.initialized);
    }

    cleanupConnection() {
      this.stopMicrophone();

      if (this.dataChannel) {
        this.dataChannel.close();
        this.dataChannel = null;
      }

      if (this.rtcPeerConnection) {
        this.rtcPeerConnection.close();
        this.rtcPeerConnection = null;
      }
    }

    failureFor(error) {
      if (error instanceof MicrophoneUnavailableError) {
        return FAILURES.microphone;
      }

      return FAILURES.connection;
    }
  }

  App.VoiceAssistantSession = VoiceAssistantSession;
}).call(this);
