import 'package:dartnissanconnect/dartnissanconnect.dart';
import 'package:dartnissanconnect/src/nissanconnect_hvac.dart';
import 'package:dartnissanconnect/src/nissanconnect_response.dart';
import 'package:dartnissanconnect/src/util/my_nissan_settings.dart';

import 'builder/leaf_battery_builder.dart';
import 'builder/leaf_climate_builder.dart';
import 'builder/leaf_cockpitstatus_builder.dart';
import 'builder/leaf_location_builder.dart';
import 'builder/leaf_stats_builder.dart';
import 'leaf_session.dart';
import 'leaf_vehicle.dart';

class NissanConnectSessionWrapper extends LeafSessionInternal {
  NissanConnectSessionWrapper(String? username, String? password)
    : super(username, password);

  late NissanConnectSession _session;

  @override
  Future<void> login() async {
    _session = NissanConnectSession();
    await _session.login(username: username!, password: password!);

    final List<VehicleInternal> newVvehicles = _session.vehicles.map((NissanConnectVehicle vehicle) =>
      NissanConnectVehicleWrapper(vehicle)).toList();

    setVehicles(newVvehicles);
  }
}

class NissanConnectVehicleWrapper extends VehicleInternal {
  NissanConnectVehicleWrapper(NissanConnectVehicle vehicle) :
    _session = vehicle.session,
    super(vehicle.nickname.toString(), vehicle.vin.toString());

  final NissanConnectSession _session;

  NissanConnectVehicle _getVehicle() =>
    _session.vehicles.firstWhere((NissanConnectVehicle v) => v.vin.toString() == vin,
      orElse: (() => throw Exception('Could not find matching vehicle: $vin number of vehicles: ${_session.vehicles.length}')) as NissanConnectVehicle Function()?);

  @override
  bool isFirstVehicle() => _session.vehicle.vin == vin;

  @override
  Future<Map<String, String>> fetchDailyStatistics(DateTime targetDate) async =>
    fetchStatistics(TimeRange.Daily, await _getVehicle().requestDailyStatistics(targetDate));

  @override
  Future<Map<String, String>> fetchMonthlyStatistics(DateTime targetDate) async =>
    fetchStatistics(TimeRange.Monthly, await _getVehicle().requestMonthlyStatistics(month: targetDate));

  Map<String, String> fetchStatistics(TimeRange targetTimeRange, NissanConnectStats stats) =>
    saveAndPrependVin(StatsInfoBuilder(targetTimeRange)
      .withTargetDate(stats.date)
      .withtravelTime(stats.travelTime)
      .withTravelDistanceMiles(stats.travelDistanceMiles)
      .withTravelDistanceKilometers(stats.travelDistanceKilometers)
      .withMilesPerKwh(stats.milesPerKWh)
      .withKilometersPerKwh(stats.kilometersPerKWh)
      .withKwhUsed(stats.kWhUsed)
      .withKwhPerMiles(stats.kWhPerMiles)
      .withKwhPerKilometers(stats.kWhPerKilometers)
      .withTripsNumber(stats.tripsNumber)
      .withKwhGained(stats.kWhGained)
      .build());

  @override
  Future<Map<String, String>> fetchBatteryStatus() async {
    await _getVehicle().requestBatteryStatusRefresh();

    final NissanConnectBattery battery = await _getVehicle().requestBatteryStatus();

    return saveAndPrependVin(BatteryInfoBuilder()
           .withChargePercentage(battery.batteryPercentage)
           .withConnectedStatus(battery.isConnected)
           .withChargingStatus(battery.isCharging)
           .withCruisingRangeAcOffKm(battery.cruisingRangeAcOffKm)
           .withCruisingRangeAcOffMiles(battery.cruisingRangeAcOffMiles)
           .withCruisingRangeAcOnKm(battery.cruisingRangeAcOnKm)
           .withCruisingRangeAcOnMiles(battery.cruisingRangeAcOnMiles)
           .withLastUpdatedDateTime(battery.dateTime)
           .withTimeToFullL2(battery.timeToFullNormal)
           .withTimeToFullL2_6kw(battery.timeToFullFast)
           .withTimeToFullTrickle(battery.timeToFullSlow)
           .withChargingSpeed(battery.chargingSpeed.toString())
           .build());
  }

  @override
  Future<bool> startCharging() =>
    _getVehicle().requestChargingStart();

  @override
  Future<Map<String, String>> fetchClimateStatus() async {
    final NissanConnectVehicle vehicle = _getVehicle();

    await vehicle.requestClimateControlStatusRefresh();
    final NissanConnectHVAC hvac = await vehicle.requestClimateControlStatus();

    return saveAndPrependVin(ClimateInfoBuilder()
            .withCabinTemperatureCelsius(hvac.cabinTemperature)
            .withHvacRunningStatus(hvac.isRunning)
            .build());
  }

  @override
  Future<bool> startClimate(int? targetTemperatureCelsius) =>
    _getVehicle().requestClimateControlOn(
      DateTime.now(),
      targetTemperatureCelsius!);

  @override
  Future<bool> stopClimate() =>
    _getVehicle().requestClimateControlOff();

  @override
  Future<Map<String, String>> fetchLocation() async {
    final NissanConnectLocation location = await _getVehicle().requestLocation();
    return saveAndPrependVin(LocationInfoBuilder()
      .withLatitude(location.latitude)
      .withLongitude(location.longitude)
      .withCoordinates(location.latitude, location.longitude)
      .build());
  }

  // dartnissanconnect >= 1.1.0 no longer provides a cockpit status request,
  // so the (still working) car-adapter cockpit endpoint is queried directly.
  @override
  Future<Map<String, String>> fetchCockpitStatus() async {
    final NissanConnectVehicle vehicle = _getVehicle();
    final NissanConnectResponse response = await vehicle.session.requestWithRetry(
      endpoint:
        '${MyNissanSettings.eu.carAdapterBaseUrl}/v1/cars/${vehicle.vin}/cockpit',
      method: 'GET');

    if (response.statusCode != 200) {
      throw StateError('Cockpit status request failed with HTTP ${response.statusCode}');
    }

    final NissanConnectCockpitStatus cockpitStatus =
      NissanConnectCockpitStatus(response.body as Map<dynamic, dynamic>);
    return saveAndPrependVin(CockpitStatusInfoBuilder()
      .withTotalMileage(cockpitStatus.totalMileage)
      .build());
  }
}
