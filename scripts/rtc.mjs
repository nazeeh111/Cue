// This diagnostic runs in an isolated browser on the compatibility runner.
// Only the three synthetic ScreenCaptureKit frames are available to this page.
let stage = 'start', lastFrame = 0, health = ''
async function finish(payload) {
  await fetch('complete', {method:'POST',body:JSON.stringify(payload)})
}
function report(error) {
  const reason = String(error?.message || error?.name || error).slice(0,100)
  return finish({error:stage+' · '+reason+' · '+lastFrame+'s · '+health})
}
const watchdog = setTimeout(() => report('timeout'), 43000)
const delay = ms => new Promise(resolve => setTimeout(resolve, ms))
const streamElement = () => {
  const video = document.createElement('video')
  video.width = 380
  video.height = 256
  video.muted = true
  video.playsInline = true
  document.body.append(video)
  return video
}
async function asset(name) {
  const image = new Image()
  image.src = name
  await image.decode()
  return image
}
function canvas() {
  const view = document.createElement('canvas')
  view.width = 760
  view.height = 512
  return view.getContext('2d', {willReadFrequently: true})
}
let positive, direct, relay
const source = canvas(), sample = canvas()
let phase = 0, counter = 0
function draw() {
  source.drawImage(phase === 2 ? relay : direct, 0, 0, 760, 512)
  // Phase zero intentionally includes the card over the slide at actual size.
  if (phase === 0) source.drawImage(positive, 168, 180, 424, 152)
  source.fillStyle = ['red','lime','blue'][phase]
  source.fillRect(0,0,24,24)
  // Keep the sender changing so a frozen stream cannot pass a frame count.
  source.fillStyle = (++counter % 2) ? 'black' : 'white'
  source.fillRect(712,0,48,32)
  source.fillStyle = '#387261'
  source.fillRect(16+counter%20*30,477,22,23)
}
function read(video) {
  sample.drawImage(video, 0, 0, 760, 512)
  const rgb = sample.getImageData(10,10,1,1).data
  return rgb[phase] > 160 && rgb[(phase+1)%3] < 110 && rgb[(phase+2)%3] < 110
}
function next(video) {
  return new Promise((resolve,reject) => {
    if (video.ended) { reject(Error('Recording ended before target')); return }
    const timeout = setTimeout(() => reject(Error('No decoded frame')), 6000)
    video.requestVideoFrameCallback((_, metadata) => {
      clearTimeout(timeout)
      lastFrame = metadata.mediaTime
      resolve(lastFrame)
    })
  })
}
function png() { return sample.canvas.toDataURL('image/png').split(',')[1] }
async function completeIce(peer) {
  if (peer.iceGatheringState === 'complete') return
  await new Promise(resolve => peer.onicegatheringstatechange = () => {
    if (peer.iceGatheringState === 'complete') resolve()
  })
}
async function record(stream) {
  const chunks = []
  const recorder = new MediaRecorder(stream, {mimeType:'video/webm;codecs=vp8'})
  const ready = new Promise((resolve,reject) => {
    recorder.ondataavailable = e => { if (e.data.size) chunks.push(e.data) }
    recorder.onstop = resolve
    recorder.onerror = () => reject(Error('MediaRecorder'))
  })
  stage = 'record ' + phase
  recorder.start()
  await delay(2400)
  recorder.stop()
  await ready
  const playback = streamElement()
  playback.src = URL.createObjectURL(new Blob(chunks, {type:recorder.mimeType}))
  const images = []
  try {
    stage = 'start playback ' + phase
    await playback.play()
    for (const at of [0.18,0.65,1.12]) {
      stage = 'playback phase ' + phase + ' at ' + at
      while (await next(playback) < at) {}
      if (!read(playback)) throw Error('Wrong phase on playback')
      images.push(png())
    }
  } finally {
    playback.pause()
    URL.revokeObjectURL(playback.src)
    playback.remove()
  }
  return images
}
async function run() {
  stage = 'load synthetic fixtures'
  ;[positive, direct, relay] = await Promise.all(['card','window','presentation'].map(asset))
  draw()
  stage = 'prepare canvas'
  const stream = source.canvas.captureStream(0)
  const camera = stream.getVideoTracks()[0]
  document.body.append(source.canvas)
  const clock = setInterval(() => { draw(); camera.requestFrame() }, 55)
  camera.requestFrame()
  const send = new RTCPeerConnection({iceServers:[]})
  const receive = new RTCPeerConnection({iceServers:[]})
  let reader
  const diagnostics = setInterval(async () => {
    const outbound = [...(await send.getStats()).values()].find(row => row.type === 'outbound-rtp')
    const inbound = [...(await receive.getStats()).values()].find(row => row.type === 'inbound-rtp')
    health = [send.connectionState,receive.connectionState,'ICE '+receive.iceConnectionState,
              'sent '+(outbound?.framesEncoded||0),'read '+(inbound?.framesDecoded||0)].join(' ')
  }, 1000)
  const track = new Promise(resolve => receive.ontrack = event => resolve(event.streams[0]))
  try {
    stage = 'exchange offer'
    send.addTrack(camera,stream)
    await send.setLocalDescription(await send.createOffer())
    await completeIce(send)
    stage = 'exchange answer'
    await receive.setRemoteDescription(send.localDescription)
    await receive.setLocalDescription(await receive.createAnswer())
    await completeIce(receive)
    await send.setRemoteDescription(receive.localDescription)
    receive.onconnectionstatechange = () => {
      if (receive.connectionState === 'failed') report('peer failed')
    }
    stage = 'receive track'
    const incoming = await track
    const receiverTrack = incoming.getVideoTracks()[0]
    stage = 'decode receiving track'
    reader = new MediaStreamTrackProcessor({track:receiverTrack}).readable.getReader()
    const results = []
    for (phase = 0; phase < 3; ++phase) {
      stage = 'stabilize live phase '+phase
      let stable = 0
      while (stable < 3) {
        const {value:frame, done} = await reader.read()
        if (done) throw Error('Receiver stopped')
        try { stable = read(frame) ? stable + 1 : 0 }
        finally { frame.close() }
      }
      const live = png()
      const frames = await record(incoming)
      results.push([live, ...frames])
    }
    stage = 'verify decoded statistics'
    const stats = await receive.getStats()
    const inbound = [...stats.values()].find(row => row.type === 'inbound-rtp' && row.kind === 'video')
    if (!(inbound?.framesDecoded > 30)) throw Error('No decoded video')
    return {results, decoded:inbound.framesDecoded, codec:stats.get(inbound.codecId)?.mimeType}
  } finally {
    clearInterval(clock)
    clearInterval(diagnostics)
    if (reader) await reader.cancel()
    stream.getTracks().forEach(track => track.stop())
    send.close()
    receive.close()
  }
}
try { await finish(await run()) }
catch (error) { await report(error) }
finally { clearTimeout(watchdog) }
