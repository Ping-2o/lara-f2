//
//  isunsupported.swift
//  lara
//
//  Device/OS support queries used by the ported Dynamic Island screens.
//  lara-f2 replaces Eagle's DarkSword/iOS 18 compatibility matrix with its
//  own signed offsets-profile gate: a device/build is supported when
//  lara_profile_init() selected a verified profile for it.
//

import Foundation
import Darwin

/// The product support levels shown to users.
enum EagleSupportStatus: String, Equatable {
    /// The engine has a path for this release, but it is not considered stable.
    case possible
    /// Confirmed on at least one device, with more device coverage still needed.
    case testedNeedsMoreTesting
    case supported
    case unsupported

    var allowsPrepare: Bool {
        self != .unsupported
    }
}

/// Stable diagnostic identifiers. These are deliberately not localized so a
/// shared report can be searched and compared across devices.
enum EagleSupportReason: String, Equatable {
    case laraProfileSupported = "lara.profile.supported"
    case laraProfileUnavailable = "lara.profile.unavailable"
    case simulator = "simulator.unsupported"
}

struct EagleSupportAssessment: Equatable {
    let status: EagleSupportStatus
    let reason: EagleSupportReason

    var allowsPrepare: Bool {
        status.allowsPrepare
    }

    /// A concise bilingual explanation suitable for a compatibility screen or
    /// diagnostic export.
    func message(spanish: Bool) -> String {
        switch reason {
        case .laraProfileSupported:
            return spanish
                ? "Esta combinación de dispositivo y compilación tiene un perfil de offsets firmado para el exploit ANE F2."
                : "This device and build combination has a signed ANE F2 offsets profile."
        case .laraProfileUnavailable:
            return spanish
                ? "Esta combinación de dispositivo y compilación no tiene un perfil de offsets firmado. El acceso se bloquea para evitar inestabilidad."
                : "This device and build combination has no signed offsets profile. Access is blocked to avoid instability."
        case .simulator:
            return spanish
                ? "El simulador no tiene acceso al kernel ni a SpringBoard."
                : "The Simulator has no kernel or SpringBoard access."
        }
    }
}

func devicemachine() -> String {
    var sysinfo = utsname()
    uname(&sysinfo)

    let mirror = Mirror(reflecting: sysinfo.machine)
    return mirror.children.reduce("") { identifier, element in
        guard let value = element.value as? Int8, value != 0 else { return identifier }
        return identifier + String(UnicodeScalar(UInt8(value)))
    }
}

/// Darwin build identifier for the running OS (for example, `24A435`).
func eagleSystemBuild() -> String? {
    var size = 0
    guard sysctlbyname("kern.osversion", nil, &size, nil, 0) == 0,
          size > 1 else {
        return nil
    }

    var buffer = [CChar](repeating: 0, count: size)
    guard sysctlbyname("kern.osversion", &buffer, &size, nil, 0) == 0 else {
        return nil
    }
    return String(cString: buffer)
}

/// Pure compatibility resolver. Accepting the version and machine explicitly
/// keeps every boundary testable without pretending a simulator has kernel
/// access.
///
/// lara-f2 supports a device/build pair when the signed offsets profile layer
/// accepts it: either the currently applied profile (after `offsets_init()`)
/// matches this machine, or a verified cached signed profile exists for the
/// machine and Darwin build.
func eagleSupportAssessment(
    version: OperatingSystemVersion,
    machine: String,
    systemBuild: String? = nil
) -> EagleSupportAssessment {
    _ = version
#if targetEnvironment(simulator)
    return EagleSupportAssessment(status: .unsupported, reason: .simulator)
#else
    let build = (systemBuild ?? eagleSystemBuild() ?? "")
        .trimmingCharacters(in: .whitespacesAndNewlines)

    if lara_profile_ready(),
       String(cString: lara_profile_selected_machine()) == machine {
        return EagleSupportAssessment(status: .supported, reason: .laraProfileSupported)
    }

    let hasVerifiedProfile: Bool = machine.withCString { machinePointer in
        build.withCString { buildPointer in
            lara_profile_supported(machinePointer, buildPointer)
        }
    }
    return hasVerifiedProfile
        ? EagleSupportAssessment(status: .supported, reason: .laraProfileSupported)
        : EagleSupportAssessment(status: .unsupported, reason: .laraProfileUnavailable)
#endif
}

func eagleSupportAssessment() -> EagleSupportAssessment {
    eagleSupportAssessment(
        version: ProcessInfo.processInfo.operatingSystemVersion,
        machine: devicemachine(),
        systemBuild: eagleSystemBuild()
    )
}

func isunsupported() -> Bool {
    !eagleSupportAssessment().allowsPrepare
}
