import { describe, expect, it } from 'vitest'
import {
  approvedOf,
  canApprove,
  draftOf,
  inputsUsed,
  isWaitingScan,
  labelOf,
  readableFile,
  scanBadge,
  sizeOf,
  type TextVersion,
  type VersionFile,
} from '../api'

const file = (id: number, role: VersionFile['role']): VersionFile => ({
  id,
  role,
  originalName: `f${id}`,
  sizeBytes: 10,
  mimeType: '',
  extension: role === 'pdf' ? 'pdf' : 'docx',
  sha256: '',
  scanStatus: 'not_scanned',
  scanDetail: '',
})

const text = (id: number, status: TextVersion['status']): TextVersion => ({
  id,
  versionNumber: id,
  status,
  body: '',
  bodySha256: '',
  changeNote: '',
  createdByName: '',
  approvedAt: '',
  approvedByName: '',
  createdAt: '',
  version: 1,
})

describe('documents api helpers', () => {
  it('lets only someone else, with the permission, approve a version once', () => {
    const can = (p: string) => p === 'documents.approve'
    const cannot = () => false

    expect(canApprove({ approvedAt: '', createdByUserId: 2 }, 1, can)).toBe(true)
    expect(canApprove({ approvedAt: '', createdByUserId: 1 }, 1, can)).toBe(false)
    expect(canApprove({ approvedAt: '', createdByUserId: '' }, 1, can)).toBe(false)
    expect(canApprove({ approvedAt: '2026-12-16T10:00:00Z', createdByUserId: 2 }, 1, can)).toBe(
      false,
    )
    expect(canApprove({ approvedAt: '', createdByUserId: 2 }, 1, cannot)).toBe(false)
  })

  it('finds the inputs a template asks for, once each, in order', () => {
    expect(
      inputsUsed(
        '{{input.executorName}} and {{ input.gift }} then {{input.executorName}} {{matter.title}}',
      ),
    ).toEqual(['executorName', 'gift'])
    expect(inputsUsed('no inputs')).toEqual([])
  })

  it('picks the draft and the approved text', () => {
    const versions = [text(3, 'draft'), text(2, 'approved'), text(1, 'retired')]
    expect(draftOf(versions)?.id).toBe(3)
    expect(approvedOf(versions)?.id).toBe(2)
    expect(draftOf([text(1, 'approved')])).toBeUndefined()
  })

  it('prefers the PDF to read, and falls back to the original', () => {
    expect(readableFile({ files: [file(1, 'original'), file(2, 'pdf')] })?.id).toBe(2)
    expect(readableFile({ files: [file(1, 'original')] })?.id).toBe(1)
  })

  it('labels sizes, scan results and values for people', () => {
    expect(sizeOf(512)).toBe('512 B')
    expect(sizeOf(1536)).toBe('1.5 KB')
    expect(sizeOf(2 * 1024 * 1024)).toBe('2.0 MB')
    expect(scanBadge('infected').severity).toBe('danger')
    expect(scanBadge('not_scanned').label).toBe('Not scanned')
    expect(labelOf('not_scanned')).toBe('Not scanned')
    expect(isWaitingScan('failed')).toBe(true)
    expect(isWaitingScan('not_scanned')).toBe(true)
    expect(isWaitingScan('infected')).toBe(false)
    expect(isWaitingScan('clean')).toBe(false)
  })
})
