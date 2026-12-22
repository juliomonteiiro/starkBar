import Foundation

final class MacMetricsSampler: MetricsSampling, @unchecked Sendable {
    private let cpu: CPUUsageSampler
    private let memory: MemoryUsageSampler
    private let gpu: GPUUsageSampler
    private let storage: StorageUsageSampler
    private let network: NetworkRateSampler
    private let battery: BatterySampler
    private let thermal: ThermalSampler

    init(
        cpu: CPUUsageSampler = CPUUsageSampler(),
        memory: MemoryUsageSampler = MemoryUsageSampler(),
        gpu: GPUUsageSampler = GPUUsageSampler(),
        storage: StorageUsageSampler = StorageUsageSampler(),
        network: NetworkRateSampler = NetworkRateSampler(),
        battery: BatterySampler = BatterySampler(),
        thermal: ThermalSampler = ThermalSampler()
    ) {
        self.cpu = cpu
        self.memory = memory
        self.gpu = gpu
        self.storage = storage
        self.network = network
        self.battery = battery
        self.thermal = thermal
    }

    func sample(_ metric: SystemMetric) -> MetricReading {
        switch metric {
        case .cpu:
            return cpu.sample()
        case .memory:
            return memory.sample()
        case .gpu:
            return gpu.sample()
        case .storage:
            return storage.sample()
        case .network:
            return network.sample()
        case .battery:
            return battery.sample()
        case .temperature, .fan:
            return thermal.sample(metric)
        }
    }
}
