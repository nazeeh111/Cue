"""Transmit ScreenCaptureKit's synthetic slide and movie frames over WebRTC.

Only used on the isolated compatibility runner. Every frame inspected by the
caller comes from the receiving track or its recording, never the sender.
"""
import asyncio
import base64
from fractions import Fraction
from io import BytesIO
from pathlib import Path

import av
import aiortc
from aiortc import RTCConfiguration, RTCPeerConnection, RTCRtpSender, VideoStreamTrack
from PIL import Image


def png(image):
    stream = BytesIO()
    image.save(stream, format="PNG")
    return base64.b64encode(stream.getvalue()).decode("ascii")


def frames_from_movie(path):
    with av.open(str(path)) as recording:
        images = [frame.to_image().convert("RGB") for frame in recording.decode(video=0)]
    if not images:
        raise ValueError("Empty ScreenCaptureKit movie")
    return images


def samples(path, frames):
    # Archive the actual incoming frames losslessly after the WebRTC codec.
    # Decode the completed video file to get the three playback samples.
    with av.open(str(path), mode="w") as output:
        video = output.add_stream("ffv1", rate=30)
        video.width, video.height = frames[0].size
        video.pix_fmt = "yuv420p"
        for index, image in enumerate(frames):
            frame = av.VideoFrame.from_image(image)
            frame.pts = index
            frame.time_base = Fraction(1, 30)
            for packet in video.encode(frame):
                output.mux(packet)
        for packet in video.encode():
            output.mux(packet)
    decoded = frames_from_movie(path)
    if len(decoded) != len(frames):
        raise ValueError("Incomplete WebRTC recording")
    return [decoded[round((len(decoded)-1)*f)] for f in (0.15, 0.5, 0.85)]


class Slide(VideoStreamTrack):
    def __init__(self, root):
        super().__init__()
        first = Image.open(root/"received.png").convert("RGB")
        other = Image.open(root/"relay"/"received.png").convert("RGB")
        visible = first.copy()
        panel = Image.open(root/"positive.png").convert("RGBA").resize((424, 192))
        visible.paste(panel, (168, 160), panel)
        self.stills = [visible, first, other]
        self.movies = [[visible], frames_from_movie(root/"received.mov"), frames_from_movie(root/"relay"/"received.mov")]
        self.phase = 0
        self.movie = False
        self.index = 0

    async def recv(self):
        pts, timebase = await self.next_timestamp()
        series = self.movies[self.phase]
        original = series[self.index % len(series)] if self.movie else self.stills[self.phase]
        image = original.resize((760, 512))
        # Tiny corner marks identify the phase and input type. No changes
        # inside the slide content, heading or center test area.
        image.paste([(255,0,0), (0,255,0), (0,0,255)][self.phase], (0,0,24,24))
        image.paste((255,255,255) if self.movie else (0,0,0), (730,0,760,24))
        image.paste((30,60,80) if self.index % 2 else (230,230,230), (728,488,760,512))
        self.index += 1
        frame = av.VideoFrame.from_image(image)
        frame.pts, frame.time_base = pts, timebase
        return frame


async def exercise(directory: Path, fixtures: Path):
    tx = RTCPeerConnection(RTCConfiguration(iceServers=[]))
    rx = RTCPeerConnection(RTCConfiguration(iceServers=[]))
    video = Slide(fixtures)
    delivery = asyncio.get_running_loop().create_future()

    @rx.on("track")
    def receive(track):
        if track.kind == "video" and not delivery.done():
            delivery.set_result(track)

    try:
        transceiver = tx.addTransceiver(video, direction="sendonly")
        codecs = [c for c in RTCRtpSender.getCapabilities("video").codecs if c.mimeType.lower() == "video/vp8"]
        if not codecs:
            raise RuntimeError("No VP8 sender")
        transceiver.setCodecPreferences(codecs)
        await tx.setLocalDescription(await tx.createOffer())
        await rx.setRemoteDescription(tx.localDescription)
        await rx.setLocalDescription(await rx.createAnswer())
        await tx.setRemoteDescription(rx.localDescription)
        remote = await delivery
        results = []
        decoded = 0

        async def collect(count, movie):
            nonlocal decoded
            video.movie = movie
            video.index = 0
            received = []
            while len(received) < count:
                frame = await asyncio.wait_for(remote.recv(), timeout=12)
                decoded += 1
                image = frame.to_image().convert("RGB")
                color = image.getpixel((12,12))
                marker = image.getpixel((744,12))
                if color[video.phase] > 160 and (min(marker) > 170 if movie else max(marker) < 85):
                    received.append(image)
            return received

        for stage in range(3):
            video.phase = stage
            still = (await collect(3, False))[-1]
            recording = await collect(30, True)
            playback = samples(directory/f"receiver-{stage}.mkv", recording)
            results.append([png(still)] + [png(frame) for frame in playback])
        stats = await rx.getStats()
        packets = sum(getattr(s,"packetsReceived",0) for s in stats.values() if s.type == "inbound-rtp")
        if not packets or tx.connectionState != "connected" or rx.connectionState != "connected":
            raise ValueError("Missing connected receiver statistics")
        print(f"::notice::aiortc {aiortc.__version__} · PyAV {av.__version__} · "
              f"{packets} inbound RTP packets · 3 complete recording segments", flush=True)
        return dict(results=results, decoded=decoded, codec="video/VP8")
    finally:
        video.stop()
        await tx.close()
        await rx.close()


def peer_frames(directory, fixtures):
    return asyncio.run(asyncio.wait_for(exercise(directory,fixtures),timeout=70))
