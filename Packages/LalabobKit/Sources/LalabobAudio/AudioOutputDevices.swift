import CoreAudio
import Foundation

/// Une sortie audio branchée (carte son, casque, AirPlay…).
public struct AudioOutputDevice: Identifiable, Hashable, Sendable {
    /// Identifiant stable entre deux branchements (UID CoreAudio).
    public let uid: String
    public let name: String
    public var id: String { uid }

    public init(uid: String, name: String) {
        self.uid = uid
        self.name = name
    }
}

/// La sortie où joue Lalabob, avec de quoi savoir si c'est le Mac lui-même (fenêtre d'accueil).
public struct AudioOutputInfo: Equatable, Sendable {
    public let uid: String
    public let name: String
    /// `kAudioDevicePropertyTransportType` (« bltn » pour une sortie intégrée au Mac).
    public let transportType: UInt32
    /// `kAudioDevicePropertyDataSource` côté sortie (« ispk » haut-parleurs, « hdpn » prise casque), `nil` si non déclaré.
    public let dataSource: UInt32?

    public init(uid: String, name: String, transportType: UInt32, dataSource: UInt32?) {
        self.uid = uid
        self.name = name
        self.transportType = transportType
        self.dataSource = dataSource
    }
}

/// Liste des sorties audio du Mac et surveillance des branchements.
public enum AudioOutputDevices {
    public static func available() -> [AudioOutputDevice] {
        deviceIDs().compactMap { id in
            guard outputChannelCount(of: id) > 0,
                let uid = string(kAudioDevicePropertyDeviceUID, of: id),
                let name = string(kAudioObjectPropertyName, of: id)
            else { return nil }
            return AudioOutputDevice(uid: uid, name: name)
        }
    }

    /// Émet à chaque branchement ou débranchement d'un périphérique audio.
    public static func changes() -> AsyncStream<Void> {
        AsyncStream { continuation in
            let queue = DispatchQueue(label: "lalabob.audio.device-changes")
            let listener: @Sendable (UInt32, UnsafePointer<AudioObjectPropertyAddress>) -> Void = { _, _ in continuation.yield() }
            var address = propertyAddress(kAudioHardwarePropertyDevices)
            AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, queue, listener)
            continuation.onTermination = { _ in
                var address = propertyAddress(kAudioHardwarePropertyDevices)
                AudioObjectRemovePropertyListenerBlock(
                    AudioObjectID(kAudioObjectSystemObject), &address, queue, listener)
            }
        }
    }

    /// La sortie où Lalabob joue : la sortie choisie (`preferredUID`) si elle est branchée, sinon la sortie par défaut du Mac
    /// (c'est la règle du moteur audio). `nil` si le Mac n'a aucune sortie.
    public static func current(preferredUID: String?) -> AudioOutputInfo? {
        guard let id = preferredUID.flatMap(deviceID(forUID:)) ?? defaultOutputDeviceID(),
            let uid = string(kAudioDevicePropertyDeviceUID, of: id),
            let name = string(kAudioObjectPropertyName, of: id)
        else { return nil }
        return AudioOutputInfo(
            uid: uid, name: name, transportType: uint32(kAudioDevicePropertyTransportType, of: id) ?? 0,
            dataSource: uint32(kAudioDevicePropertyDataSource, of: id, scope: kAudioObjectPropertyScopeOutput))
    }

    // MARK: - Volume de la sortie

    /// Volume général d'une sortie (0…1), celui du réglage Son de macOS. `uid` nul = sortie par défaut du Mac.
    /// `nil` si la sortie n'a pas de réglage de volume (certaines cartes son USB : le volume est sur l'appareil).
    public static func outputVolume(uid: String?) -> Float? {
        guard let id = outputDeviceID(uid: uid), var address = volumeAddress(of: id) else { return nil }
        var value = Float32(0)
        var size = UInt32(MemoryLayout<Float32>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr else { return nil }
        return min(max(value, 0), 1)
    }

    /// Règle le volume général de la sortie (0…1). `false` si la sortie ne s'y prête pas.
    @discardableResult
    public static func setOutputVolume(_ volume: Float, uid: String?) -> Bool {
        guard let id = outputDeviceID(uid: uid), var address = volumeAddress(of: id) else { return false }
        var value = Float32(min(max(volume, 0), 1))
        return AudioObjectSetPropertyData(id, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &value) == noErr
    }

    /// Émet à chaque changement du volume de la sortie (touches volume du Mac, Réglages Système…).
    public static func outputVolumeChanges(uid: String?) -> AsyncStream<Void> {
        AsyncStream { continuation in
            guard let id = outputDeviceID(uid: uid), let found = volumeAddress(of: id) else {
                continuation.finish()
                return
            }
            let queue = DispatchQueue(label: "lalabob.audio.volume-changes")
            let listener: @Sendable (UInt32, UnsafePointer<AudioObjectPropertyAddress>) -> Void = { _, _ in continuation.yield() }
            var address = found
            AudioObjectAddPropertyListenerBlock(id, &address, queue, listener)
            continuation.onTermination = { _ in
                var address = found
                AudioObjectRemovePropertyListenerBlock(id, &address, queue, listener)
            }
        }
    }

    private static func outputDeviceID(uid: String?) -> AudioDeviceID? {
        uid.flatMap(deviceID(forUID:)) ?? defaultOutputDeviceID()
    }

    /// Adresse du volume « principal » (`'vmvc'`, le même que la touche volume du Mac) si elle existe et se règle.
    private static func volumeAddress(of device: AudioDeviceID) -> AudioObjectPropertyAddress? {
        let virtualMainVolume: AudioObjectPropertySelector = 0x766D_7663  // 'vmvc'
        var address = propertyAddress(virtualMainVolume, scope: kAudioObjectPropertyScopeOutput)
        guard AudioObjectHasProperty(device, &address) else { return nil }
        var settable: DarwinBoolean = false
        guard AudioObjectIsPropertySettable(device, &address, &settable) == noErr, settable.boolValue else { return nil }
        return address
    }

    // MARK: - Utilisé par le moteur

    static func deviceID(forUID uid: String) -> AudioDeviceID? {
        deviceIDs().first { string(kAudioDevicePropertyDeviceUID, of: $0) == uid && outputChannelCount(of: $0) > 0 }
    }

    static func defaultOutputDeviceID() -> AudioDeviceID? {
        var address = propertyAddress(kAudioHardwarePropertyDefaultOutputDevice)
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id)
        return status == noErr && id != 0 ? id : nil
    }

    // MARK: - CoreAudio

    private static func propertyAddress(
        _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func deviceIDs() -> [AudioDeviceID] {
        var address = propertyAddress(kAudioHardwarePropertyDevices)
        let system = AudioObjectID(kAudioObjectSystemObject)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    private static func outputChannelCount(of device: AudioDeviceID) -> Int {
        var address = propertyAddress(kAudioDevicePropertyStreamConfiguration, scope: kAudioObjectPropertyScopeOutput)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(device, &address, 0, nil, &size) == noErr, size > 0 else { return 0 }
        let raw = UnsafeMutableRawPointer.allocate(
            byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { raw.deallocate() }
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, raw) == noErr else { return 0 }
        let list = UnsafeMutableAudioBufferListPointer(raw.assumingMemoryBound(to: AudioBufferList.self))
        return list.reduce(0) { $0 + Int($1.mNumberChannels) }
    }

    private static func uint32(
        _ selector: AudioObjectPropertySelector, of object: AudioObjectID,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> UInt32? {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    private static func string(_ selector: AudioObjectPropertySelector, of object: AudioObjectID) -> String? {
        var address = propertyAddress(selector)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }
}
