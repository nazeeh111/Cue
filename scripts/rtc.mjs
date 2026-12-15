// This diagnostic runs in an isolated browser on the compatibility runner.
// Only the three synthetic ScreenCaptureKit frames are available to this page.
const delay = ms => new Promise(resolve => setTimeout(resolve, ms))
const streamElement = () => {
  const video = document.createElement('video')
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
const [positive, direct, relay] = await Promise.all(['card','window','presentation'].map(asset))
const source = canvas(), sample = canvas()
let phase = 0, counter = 0
function draw() {
  source.drawImage(phase === 2 ? relay : direct, 0, 0, 760, 512)
  // Phase zero intentionally includes the card over the slide at actual size.
  if (phase === 0) source.drawImage(positive, 168, 160, 424, 192)
  source.fillStyle = ['red','lime','blue'][phase]
  source.fillRect(0,0,24,24)
  // Keep the sender changing so a frozen stream cannot pass a frame count.
  source.fillStyle = (++counter % 2) ? 'black' : 'white'
  source.fillRect(738,0,22,22)
}
function read(video) {
  sample.drawImage(video, 0, 0, 760, 512)
  const rgb = sample.getImageData(10,10,1,1).data
  return rgb[phase] > 160 && rgb[(phase+1)%3] < 110 && rgb[(phase+2)%3] < 110
}
function next(video) {
  return new Promise(resolve => video.requestVideoFrameCallback((_, metadata) => resolve(metadata.mediaTime)))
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
  recorder.start()
  await delay(1900)
  recorder.stop()
  await ready
  const playback = streamElement()
  playback.src = URL.createObjectURL(new Blob(chunks, {type:recorder.mimeType}))
  const images = []
  try {
    await playback.play()
    for (const at of [0.18,0.65,1.12]) {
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
  draw()
  const clock = setInterval(draw, 55)
  const stream = source.canvas.captureStream(18)
  const send = new RTCPeerConnection({iceServers:[]})
  const receive = new RTCPeerConnection({iceServers:[]})
  const remote = streamElement()
  const track = new Promise(resolve => receive.ontrack = event => resolve(event.streams[0]))
  try {
    send.addTrack(stream.getVideoTracks()[0],stream)
    await send.setLocalDescription(await send.createOffer())
    await completeIce(send)
    await receive.setRemoteDescription(send.localDescription)
    await receive.setLocalDescription(await receive.createAnswer())
    await completeIce(receive)
    await send.setRemoteDescription(receive.localDescription)
    remote.srcObject = await track
    await remote.play()
    const results = []
    for (phase = 0; phase < 3; ++phase) {
      let stable = 0
      while (stable < 3) {
        await next(remote)
        stable = read(remote) ? stable + 1 : 0
      }
      const live = png()
      const frames = await record(remote.srcObject)
      results.push([live, ...frames])
    }
    const report = await receive.getStats()
    const inbound = [...report.values()].find(row => row.type === 'inbound-rtp' && row.kind === 'video')
    if (!(inbound?.framesDecoded > 30)) throw Error('No decoded video')
    return {results, decoded:inbound.framesDecoded, codec:report.get(inbound.codecId)?.mimeType}
  } finally {
    clearInterval(clock)
    remote.remove()
    stream.getTracks().forEach(track => track.stop())
    send.close()
    receive.close()
  }
}
let payload
try { payload = await run() }
catch (error) { payload = {error:String(error.message || error.name).slice(0,100)} }
await fetch('complete', {method:'POST', body:JSON.stringify(payload)})
