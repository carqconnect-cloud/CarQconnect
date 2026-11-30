import { ApiError } from '../../../common/utils/apiError';
import { computeReminderStatus } from '../../vehicles/vehicle.service';
import { adminVehicleRepository } from './adminVehicle.repository';
import { ListAdminVehiclesQuery } from './adminVehicle.schema';

/**
 * Super Admin service for vehicle management, QR code linking, and reminder status.
 */
function formatFuelLabel(fuel: string): string {
  switch (fuel) {
    case 'PETROL':
      return 'Petrol';
    case 'DIESEL':
      return 'Diesel';
    case 'CNG':
      return 'CNG';
    case 'ELECTRIC':
      return 'Electric';
    case 'HYBRID':
      return 'Hybrid';
    default:
      return fuel;
  }
}

function normalizeReg(val?: string | null): string {
  return (val || '').replace(/[^a-zA-Z0-9]/g, '').toUpperCase();
}

function partitionVehicleDocuments(v: any) {
  const directDocs: any[] = Array.isArray(v.documents) ? v.documents : [];
  const allUserDocs: any[] = Array.isArray(v.user?.documents) ? v.user.documents : [];
  const seenIds = new Set(directDocs.map((d) => d.id));
  const vehicleRegs = new Set([normalizeReg(v.reg), normalizeReg(v.regNumber)].filter(Boolean));

  const matchedUserDocs: any[] = [];
  const otherUserDocs: any[] = [];

  for (const d of allUserDocs) {
    if (seenIds.has(d.id)) continue;
    const docReg = normalizeReg(d.regNumber);
    if (d.vehicleId === v.id || (!d.vehicleId && docReg && vehicleRegs.has(docReg))) {
      seenIds.add(d.id);
      matchedUserDocs.push(d);
    } else if (!d.vehicleId) {
      otherUserDocs.push(d);
    }
  }

  return {
    vehicleDocs: [...directDocs, ...matchedUserDocs],
    userDocs: otherUserDocs,
  };
}

export const adminVehicleService = {
  async listVehicles(query: ListAdminVehiclesQuery) {
    const { items, total } = await adminVehicleRepository.listVehicles(query);

    const projectedItems = items.map((v) => {
      const { vehicleDocs } = partitionVehicleDocuments(v);
      // Find earliest doc expiry between vehicle.docExpiry and documents
      const docExpiries = [
        ...vehicleDocs.map((d) => (d.expiryDate ? new Date(d.expiryDate).getTime() : null)),
        v.docExpiry ? new Date(v.docExpiry).getTime() : null,
      ].filter((t): t is number => t !== null && !isNaN(t));

      const earliestExpiry = docExpiries.length > 0 ? new Date(Math.min(...docExpiries)) : null;
      const reminder = computeReminderStatus(earliestExpiry);
      const ownerName = `${v.user.firstName || ''} ${v.user.lastName || ''}`.trim() || v.user.email;
      const reg = v.reg || v.regNumber || '—';
      const model = v.model || v.name || '—';
      const qrLinked = Boolean(v.qrCode);
      const qrCodeValue = v.qrCode?.code || null;
      const qrStatus = v.qrCode ? (v.qrCode.isActive ? (v.qrCode.status?.toLowerCase() || 'active') : 'inactive') : null;

      return {
        id: v.id,
        reg,
        model,
        name: v.name,
        regNumber: v.regNumber,
        fuel: formatFuelLabel(v.fuel),
        fuelType: v.fuel,
        ownerId: v.user.id,
        ownerName,
        ownerEmail: v.user.email,
        ownerPhone: v.user.phone,
        mileage: v.mileage,
        isDefault: v.isDefault,
        qrLinked,
        qrCode: qrCodeValue ? { code: qrCodeValue, status: qrStatus, tagId: qrCodeValue } : null,
        qrTag: v.qrCode ? { id: v.qrCode.id, tagId: v.qrCode.code, isActive: v.qrCode.isActive } : null,
        gpsLinked: Boolean(v.gpsDevice),
        gpsDevice: v.gpsDevice,
        docExpiry: earliestExpiry ? earliestExpiry.toISOString() : null,
        reminderStatus: reminder.status,
        reminderLabel: reminder.label,
        daysRemaining: reminder.daysRemaining,
        addedAt: v.createdAt.toISOString(),
        createdAt: v.createdAt.toISOString(),
      };
    });

    const totalPages = Math.ceil(total / query.limit) || 1;

    return {
      items: projectedItems,
      total,
      page: query.page,
      limit: query.limit,
      totalPages,
    };
  },

  async getVehicleById(id: string) {
    const v = await adminVehicleRepository.findById(id);
    if (!v) {
      throw ApiError.notFound('Vehicle not found');
    }

    const reg = v.reg || v.regNumber || '—';
    const model = v.model || v.name || '—';
    const ownerName = `${v.user.firstName || ''} ${v.user.lastName || ''}`.trim() || v.user.email;

    const { vehicleDocs, userDocs } = partitionVehicleDocuments(v);

    const mapDoc = (d: any, sourceLabel: string) => {
      const docReminder = computeReminderStatus(d.expiryDate);
      return {
        id: d.id,
        type: d.docType || d.title || 'Document',
        title: d.title || d.docType || 'Document',
        documentNumber: d.regNumber || d.ownerName || '—',
        regNumber: d.regNumber || null,
        ownerName: d.ownerName || null,
        expiryDate: d.expiryDate ? (d.expiryDate instanceof Date ? d.expiryDate.toISOString() : new Date(d.expiryDate).toISOString()) : null,
        issueDate: d.issueDate ? (d.issueDate instanceof Date ? d.issueDate.toISOString() : new Date(d.issueDate).toISOString()) : null,
        status: d.status || 'ACTIVE',
        reminderStatus: docReminder.status,
        reminderLabel: docReminder.label,
        daysRemaining: docReminder.daysRemaining,
        notes: d.subtitle || null,
        frontImageUrl: d.frontImageUrl,
        backImageUrl: d.backImageUrl,
        source: sourceLabel,
        createdAt: d.createdAt instanceof Date ? d.createdAt.toISOString() : new Date(d.createdAt).toISOString(),
      };
    };

    // Map vehicle documents from unified documents table
    const combinedDocs = vehicleDocs.map((d) => mapDoc(d, 'Vehicle Document'));
    const mappedUserDocs = userDocs.map((d) => mapDoc(d, 'User Document'));

    // Compute earliest document expiry
    const docExpiries = [
      ...combinedDocs.map((d) => (d.expiryDate ? new Date(d.expiryDate).getTime() : null)),
      v.docExpiry ? new Date(v.docExpiry).getTime() : null,
    ].filter((t): t is number => t !== null && !isNaN(t));

    const earliestExpiry = docExpiries.length > 0 ? new Date(Math.min(...docExpiries)) : null;
    const reminder = computeReminderStatus(earliestExpiry);

    // Reminders from user
    const reminders = (v.user.reminders || []).map((r) => ({
      id: r.id,
      title: r.title,
      description: r.description,
      type: r.type,
      date: r.date ? r.date.toISOString() : null,
      time: r.time,
      isActive: r.isActive,
      createdAt: r.createdAt.toISOString(),
    }));

    const qrCode = v.qrCode;
    const qrLinked = Boolean(qrCode);
    const qrCodeValue = qrCode?.code || null;
    const qrStatus = qrCode ? (qrCode.isActive ? (qrCode.status?.toLowerCase() || 'active') : 'inactive') : null;

    const auditLogs = await adminVehicleRepository.findAuditActivity(id);
    const activityTimeline: Array<{
      id: string;
      action: string;
      category: string;
      label: string;
      details: string;
      actorId: string | null;
      actorName: string;
      createdAt: string;
    }> = auditLogs.map((log) => {
      let label = 'Vehicle activity recorded';
      if (log.action === 'vehicle.created') label = 'Vehicle added to garage';
      if (log.action === 'vehicle.updated') label = 'Vehicle details updated';
      if (log.action === 'vehicle.deleted') label = 'Vehicle deleted from garage';

      const actorName = log.actor
        ? `${log.actor.firstName} ${log.actor.lastName}`.trim()
        : 'System';

      return {
        id: log.id,
        action: log.action,
        category: 'Vehicle',
        label,
        details: `By ${actorName}`,
        actorId: log.actorId,
        actorName,
        createdAt: log.createdAt.toISOString(),
      };
    });

    if (!activityTimeline.some((a) => a.action === 'vehicle.created')) {
      activityTimeline.push({
        id: `tl_${v.id}_created`,
        action: 'vehicle.created',
        category: 'Vehicle',
        label: `Vehicle registered (${reg} · ${model})`,
        details: `By ${ownerName}`,
        actorId: v.userId,
        actorName: ownerName,
        createdAt: v.createdAt.toISOString(),
      });
    }

    // Add document upload activities
    for (const d of [...combinedDocs, ...mappedUserDocs]) {
      const regInfo = d.regNumber ? ` · ${d.regNumber}` : '';
      const expInfo = d.expiryDate
        ? ` · Expires ${new Date(d.expiryDate).toLocaleDateString('en-IN', { day: '2-digit', month: 'short', year: 'numeric' })}`
        : '';
      activityTimeline.push({
        id: `tl_doc_${d.id}`,
        action: 'document.uploaded',
        category: 'Document',
        label: `Document uploaded: ${d.title}${regInfo}`,
        details: `${d.source}${expInfo}`,
        actorId: v.userId,
        actorName: ownerName,
        createdAt: d.createdAt,
      });
    }

    // Add trip activities
    for (const t of (v.user as any).trips || []) {
      const distInfo = t.distance ? ` · ${t.distance}` : '';
      const durInfo = t.duration ? ` (${t.duration})` : '';
      const tripTs = t.completedAt || t.startedAt || t.createdAt;
      activityTimeline.push({
        id: `tl_trip_${t.id}`,
        action: `trip.${String(t.status || 'planned').toLowerCase()}`,
        category: 'Trip',
        label: `Trip (${t.status || 'PLANNED'}): ${t.fromName} → ${t.toName}`,
        details: `${t.title ? `${t.title}${distInfo}${durInfo}` : `${distInfo.replace(/^ · /, '')}${durInfo}` || 'Trip recorded'}`.trim(),
        actorId: v.userId,
        actorName: ownerName,
        createdAt: tripTs instanceof Date ? tripTs.toISOString() : new Date(tripTs).toISOString(),
      });
    }

    // Add QR assignment activities
    const qrHist = (v as any).qrHistory || [];
    for (const qh of qrHist) {
      activityTimeline.push({
        id: `tl_qr_${qh.id}`,
        action: 'qr.assigned',
        category: 'QR',
        label: `QR Tag ${qh.unassignedAt ? 'unlinked' : 'linked'}: ${qh.qrCodeValue || qrCodeValue || 'QR'}`,
        details: qh.reason || 'Smart QR Tag activity',
        actorId: v.userId,
        actorName: ownerName,
        createdAt: (qh.createdAt instanceof Date ? qh.createdAt : new Date(qh.createdAt)).toISOString(),
      });
    }
    if (qrHist.length === 0 && qrCode) {
      activityTimeline.push({
        id: `tl_qr_current_${qrCode.id}`,
        action: 'qr.linked',
        category: 'QR',
        label: `QR Tag linked: ${qrCode.code}`,
        details: `Status: ${qrStatus || 'active'}`,
        actorId: v.userId,
        actorName: ownerName,
        createdAt: (qrCode.updatedAt || qrCode.createdAt).toISOString(),
      });
    }

    // Add GPS device activities
    const gpsHist = (v as any).gpsHistory || [];
    for (const gh of gpsHist) {
      activityTimeline.push({
        id: `tl_gps_${gh.id}`,
        action: 'gps.assigned',
        category: 'GPS',
        label: `GPS Device ${gh.unassignedAt ? 'unlinked' : 'linked'}: ${gh.imei || v.gpsDevice?.imei || 'Tracker'}`,
        details: gh.reason || 'GPS tracking activity',
        actorId: v.userId,
        actorName: ownerName,
        createdAt: (gh.createdAt instanceof Date ? gh.createdAt : new Date(gh.createdAt)).toISOString(),
      });
    }
    if (gpsHist.length === 0 && v.gpsDevice) {
      activityTimeline.push({
        id: `tl_gps_current_${v.gpsDevice.id}`,
        action: 'gps.linked',
        category: 'GPS',
        label: `GPS Device linked: ${v.gpsDevice.imei}`,
        details: `Status: ${v.gpsDevice.status}`,
        actorId: v.userId,
        actorName: ownerName,
        createdAt: (v.gpsDevice.updatedAt || v.gpsDevice.createdAt).toISOString(),
      });
    }

    // Add reminder activities
    for (const r of reminders) {
      activityTimeline.push({
        id: `tl_rem_${r.id}`,
        action: 'reminder.created',
        category: 'Reminder',
        label: `Reminder set: ${r.title}`,
        details: r.description || r.type || 'Vehicle reminder',
        actorId: v.userId,
        actorName: ownerName,
        createdAt: r.createdAt,
      });
    }

    activityTimeline.sort(
      (a, b) => new Date(b.createdAt).getTime() - new Date(a.createdAt).getTime(),
    );

    return {
      id: v.id,
      reg,
      model,
      name: v.name,
      regNumber: v.regNumber,
      imagePath: v.imagePath,
      fuel: formatFuelLabel(v.fuel),
      fuelType: v.fuel,
      mileage: v.mileage,
      isDefault: v.isDefault,
      docExpiry: earliestExpiry ? earliestExpiry.toISOString() : null,
      reminderStatus: reminder.status,
      reminderLabel: reminder.label,
      daysRemaining: reminder.daysRemaining,
      addedAt: v.createdAt.toISOString(),
      createdAt: v.createdAt.toISOString(),
      updatedAt: v.updatedAt.toISOString(),
      owner: {
        id: v.user.id,
        firstName: v.user.firstName,
        lastName: v.user.lastName,
        fullName: ownerName,
        email: v.user.email,
        phone: v.user.phone,
      },
      ownerName,
      ownerId: v.user.id,
      ownerEmail: v.user.email,
      ownerPhone: v.user.phone,
      qrLinked,
      qrCode: qrCodeValue ? { code: qrCodeValue, status: qrStatus, tagId: qrCodeValue } : null,
      qrTag: qrCode ? { id: qrCode.id, tagId: qrCode.code, isActive: qrCode.isActive, callOwner: qrCode.callOwner, sendMessage: qrCode.sendMessage, emergencyContact: qrCode.emergencyContact, bloodGroupVisibility: qrCode.bloodGroupVisibility } : null,
      gpsLinked: Boolean(v.gpsDevice),
      gpsDevice: v.gpsDevice,
      documents: combinedDocs,
      userDocuments: mappedUserDocs,
      reminders,
      links: {
        qr: {
          linked: qrLinked,
          code: qrCodeValue,
          tagId: qrCodeValue,
          status: qrStatus,
          callOwner: qrCode?.callOwner ?? false,
          sendMessage: qrCode?.sendMessage ?? false,
          emergencyContact: qrCode?.emergencyContact ?? false,
          bloodGroupVisibility: qrCode?.bloodGroupVisibility ?? false,
          domainStatus: qrLinked ? 'ACTIVE' : 'NOT_YET_BUILT',
        },
        gps: v.gpsDevice
          ? {
              linked: true,
              id: v.gpsDevice.id,
              imei: v.gpsDevice.imei,
              status: v.gpsDevice.status.toLowerCase(),
              battery: v.gpsDevice.batteryLevel ?? null,
              signal: v.gpsDevice.signalStrength ?? null,
              lastSeen: v.gpsDevice.lastSeenAt ? v.gpsDevice.lastSeenAt.toISOString() : null,
              domainStatus: 'ACTIVE',
            }
          : {
              linked: false,
              imei: null,
              status: null,
              domainStatus: 'NOT_YET_BUILT',
            },
      },
      activity: activityTimeline,
    };
  },
};
