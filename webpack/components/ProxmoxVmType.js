/* eslint-disable max-lines */
import React, { useState, useEffect } from 'react';
import {
  PageSection,
  Divider,
  Tabs,
  Tab,
  TabTitleText,
  Spinner,
  Bullseye,
} from '@patternfly/react-core';
import PropTypes from 'prop-types';
import { sprintf, translate as __ } from 'foremanReact/common/I18n';
import { API } from 'foremanReact/redux/API';
import { ProxmoxBiosProvider } from './ProxmoxBiosContext';

import { networkSelected } from './ProxmoxVmUtils';
import ProxmoxComputeSelectors from './ProxmoxComputeSelectors';
import ProxmoxServerStorage from './ProxmoxServer/ProxmoxServerStorage';
import ProxmoxServerOptions from './ProxmoxServer/ProxmoxServerOptions';
import ProxmoxServerNetwork from './ProxmoxServer/ProxmoxServerNetwork';
import ProxmoxServerHardware from './ProxmoxServer/ProxmoxServerHardware';
import ProxmoxContainerNetwork from './ProxmoxContainer/ProxmoxContainerNetwork';
import ProxmoxContainerOptions from './ProxmoxContainer/ProxmoxContainerOptions';
import ProxmoxContainerStorage from './ProxmoxContainer/ProxmoxContainerStorage';
import ProxmoxContainerHardware from './ProxmoxContainer/ProxmoxContainerHardware';
import InputField from './common/FormInputs';
import WarningMessage from './common/WarningMessage';
import GeneralTabContent from './GeneralTabContent';
import useInheritedImageSelection from './hooks/useInheritedImageSelection';

const ProxmoxVmType = ({
  vmAttrs,
  images,
  fromProfile,
  newVm,
  registerComp,
  untemplatable,
  computeResourceId,
  canAttachCdromImage,
  propsLoaded,
}) => {
  const [activeTabKey, setActiveTabKey] = useState(0);
  const handleTabClick = (event, tabIndex) => setActiveTabKey(tabIndex);

  const [general, setGeneral] = useState(vmAttrs);
  const [provisionMethodState, setProvisionMethodState] = useState(
    document.querySelector('input[name="host[provision_method]"]:checked')
      ?.value || 'build'
  );
  const paramScope = fromProfile
    ? 'compute_attribute[vm_attrs]'
    : 'host[compute_attributes]';

  const [metaLoaded, setMetaLoaded] = useState(!!propsLoaded);
  const [metaError, setMetaError] = useState(false);
  const [failedSections, setFailedSections] = useState([]);
  const [skippedNodes, setSkippedNodes] = useState([]);
  const [metaNodes, setMetaNodes] = useState([]);
  const [metaPools, setMetaPools] = useState([]);
  const [metaStorages, setMetaStorages] = useState([]);
  const [metaBridges, setMetaBridges] = useState([]);
  const [metaImages, setMetaImages] = useState(images || []);
  const [selectedImageId, setSelectedImageId] = useState(
    provisionMethodState === 'image'
      ? (document.querySelector('#image_selection select')
          ? document.querySelector('#image_selection select')?.value
          : document.querySelector('[name$="[image_id]"]')?.value) ?? null
      : null
  );
  const selectedImage =
    provisionMethodState === 'image'
      ? metaImages.find(image => image.uuid === selectedImageId)
      : null;
  const inheritedImageId = general?.imageId?.value;

  useInheritedImageSelection({
    fromProfile,
    inheritedImageId,
    newVm,
    provisionMethod: provisionMethodState,
    setSelectedImageId,
  });

  useEffect(() => {
    if (provisionMethodState !== 'image') {
      if (selectedImageId !== null) {
        setSelectedImageId(null);
      }
      return;
    }

    if (selectedImageId !== null) return;

    const imageSelect = document.querySelector('#image_selection select');
    const domValue =
      (imageSelect ? imageSelect.value : null) ??
      document.querySelector('[name$="[image_id]"]')?.value ??
      null;

    if (domValue !== null) {
      setSelectedImageId(domValue || null);
      return;
    }

    if (metaImages.length === 1 && provisionMethodState === 'image') {
      setSelectedImageId(metaImages[0].uuid);
    }
  }, [metaImages, selectedImageId, provisionMethodState]);

  useEffect(() => {
    if (registerComp) return undefined;
    if (metaLoaded) return undefined;
    if (!computeResourceId) return undefined;

    let isMounted = true;

    const fetchMetadata = async () => {
      try {
        const { data } = await API.get(
          `/foreman_fog_proxmox/metadata/${computeResourceId}`
        );
        if (!isMounted) return;
        setMetaNodes(data?.nodes || []);
        setMetaPools(data?.pools || []);
        setMetaStorages(data?.storages || []);
        setMetaBridges(data?.bridges || []);
        setMetaImages(data?.images || []);
        const { failed_metadata_sections: failedMetadataSections = [] } =
          data || {};
        setFailedSections(failedMetadataSections);
        const { skipped_nodes: skippedNodeNames = [] } = data || {};
        setSkippedNodes(skippedNodeNames);
        setMetaLoaded(true);
        setMetaError(false);
      } catch (error) {
        if (!isMounted) return;
        setMetaError(true);
        setMetaLoaded(true);
      }
    };

    fetchMetadata();

    return () => {
      isMounted = false;
    };
  }, [computeResourceId, metaLoaded, registerComp]);

  const nodesMap =
    metaNodes.length > 0
      ? metaNodes.map(node => ({
          value: node.node,
          disabled: node.status !== 'online',
          label:
            node.status !== 'online'
              ? `${node.node} (${node.status || __('Unknown')})`
              : node.node,
        }))
      : [];

  const imagesMap =
    metaImages.length > 0
      ? [
          { value: '', label: '' },
          ...metaImages.map(image => ({
            value: image.uuid,
            label: image.name,
          })),
        ]
      : [];

  const poolsMap =
    metaPools.length > 0
      ? [
          { value: '', label: '' },
          ...metaPools.map(pool => ({
            value: pool.poolid,
            label: pool.poolid,
          })),
        ]
      : [];

  const [filteredBridges, setFilteredBridges] = useState([]);

  const typeValue = general?.type?.value;
  const nodeIdValue = general?.nodeId?.value;
  const isSelectedNodeUnavailable = metaNodes.some(
    node => node.node === nodeIdValue && node.status !== 'online'
  );

  useEffect(() => {
    if (!registerComp && !fromProfile) {
      networkSelected(typeValue);
    }
  }, [typeValue, registerComp, fromProfile]);

  useEffect(() => {
    if (registerComp) return;
    const filtered = metaBridges.filter(
      bridge => bridge.node_id === nodeIdValue
    );
    setFilteredBridges(filtered);
  }, [nodeIdValue, metaBridges, registerComp]);

  useEffect(() => {
    const handler = event => {
      if (event.target?.name !== 'host[provision_method]') return;
      setProvisionMethodState(event.target.value);
    };
    document.addEventListener('change', handler);
    return () => {
      document.removeEventListener('change', handler);
    };
  }, []);

  useEffect(() => {
    const handler = event => {
      if (provisionMethodState !== 'image') return;
      const { target } = event;
      if (!target) return;
      const { value: targetValue } = target;
      if (
        target.closest('#image_selection') ||
        target.name?.endsWith('[image_id]')
      ) {
        setSelectedImageId(targetValue || null);
        setGeneral(prevGeneral =>
          prevGeneral?.imageId
            ? {
                ...prevGeneral,
                imageId: { ...prevGeneral.imageId, value: targetValue },
              }
            : prevGeneral
        );
      }
    };

    document.addEventListener('change', handler);
    return () => {
      document.removeEventListener('change', handler);
    };
  }, [provisionMethodState]);

  if (registerComp) {
    return null;
  }

  const componentMap = {
    qemu: {
      options: <ProxmoxServerOptions options={vmAttrs} />,
      hardware: (
        <ProxmoxServerHardware hardware={vmAttrs} paramScope={paramScope} />
      ),
      network: (
        <ProxmoxServerNetwork
          network={vmAttrs?.interfaces || []}
          bridges={filteredBridges}
          paramScope={paramScope}
        />
      ),
      storage: (
        <ProxmoxServerStorage
          storage={vmAttrs?.disks || []}
          efidisk={vmAttrs?.efidisk || []}
          storages={metaStorages}
          fromProfile={fromProfile}
          nodeId={general?.nodeId?.value}
          vmId={general?.vmid?.value}
          bootOrder={vmAttrs?.boot?.value || ''}
          paramScope={paramScope}
          isLoading={!metaLoaded}
          isTabActive={activeTabKey === 4}
          computeResourceId={computeResourceId}
          canAttachCdromImage={canAttachCdromImage}
          selectedImage={selectedImage}
          provisionMethodState={provisionMethodState}
        />
      ),
    },
    lxc: {
      options: (
        <ProxmoxContainerOptions
          options={vmAttrs}
          storages={metaStorages}
          paramScope={paramScope}
          nodeId={general?.nodeId?.value}
          computeResourceId={computeResourceId}
          newVm={newVm}
          fromProfile={fromProfile}
          imageBased={
            provisionMethodState === 'image' || Boolean(general?.imageId?.value)
          }
        />
      ),
      hardware: <ProxmoxContainerHardware hardware={vmAttrs} />,
      network: (
        <ProxmoxContainerNetwork
          network={vmAttrs?.interfaces || []}
          bridges={filteredBridges}
          paramScope={paramScope}
        />
      ),
      storage: (
        <ProxmoxContainerStorage
          storage={vmAttrs?.disks || []}
          storages={metaStorages}
          nodeId={general?.nodeId?.value}
          paramScope={paramScope}
          isLoading={!metaLoaded}
          computeResourceId={computeResourceId}
          isTabActive={activeTabKey === 4}
        />
      ),
    },
  };

  const handleChange = e => {
    const { name, type, checked, value: targetValue } = e.target;
    let value;
    if (type === 'checkbox') {
      value = checked ? '1' : '0';
    } else {
      value = targetValue;
    }

    if (name?.endsWith('[image_id]') && fromProfile) {
      setSelectedImageId(value || null);
      setProvisionMethodState('image');
    }

    const updatedKey = Object.keys(general).find(
      key => general[key].name === name
    );

    setGeneral(prevGeneral => ({
      ...prevGeneral,
      [updatedKey]: { ...prevGeneral[updatedKey], value },
    }));
  };

  return (
    <ProxmoxBiosProvider
      initialEfiDiskSelected={
        !!(vmAttrs?.efidisk && Object.keys(vmAttrs.efidisk).length > 0)
      }
    >
      <div>
        <InputField
          name={general?.type?.name}
          label={__('Type')}
          required
          onChange={handleChange}
          value={general?.type?.value}
          options={ProxmoxComputeSelectors.proxmoxTypesMap}
          disabled={!newVm}
          type="select"
        />

        {!metaLoaded && (
          <PageSection padding={{ default: 'noPadding' }}>
            <Divider component="li" style={{ marginBottom: '1rem' }} />
            <Bullseye>
              <Spinner size="lg" />
            </Bullseye>
          </PageSection>
        )}

        {metaError && (
          <div style={{ color: '#c9190b', fontSize: '14px', marginTop: '8px' }}>
            {__(
              'Failed to load Proxmox metadata. Please check your compute resource connection.'
            )}
          </div>
        )}

        {metaLoaded && !metaError && metaNodes.length === 0 && (
          <WarningMessage id="proxmox-empty-nodes-warning">
            {__(
              'No Proxmox nodes are available. Please check your compute resource connection and node availability.'
            )}
          </WarningMessage>
        )}

        {failedSections.includes('images') && (
          <WarningMessage id="proxmox-images-warning">
            {__(
              'Failed to load Proxmox images. Please check your compute resource connection.'
            )}
          </WarningMessage>
        )}

        {failedSections
          .filter(
            section =>
              section.startsWith('storages:') || section.startsWith('bridges:')
          )
          .map(section => (
            <WarningMessage
              key={section}
              id={`proxmox-node-warning-${section}`}
            >
              {section.startsWith('storages:')
                ? sprintf(
                    __('Failed to load Proxmox storages for node %s.'),
                    section.slice('storages:'.length)
                  )
                : sprintf(
                    __('Failed to load Proxmox bridges for node %s.'),
                    section.slice('bridges:'.length)
                  )}
            </WarningMessage>
          ))}

        <Tabs
          ouiaId="proxmox-vm-type-tabs-options"
          activeKey={activeTabKey}
          onSelect={handleTabClick}
          aria-label="Options tabs"
          role="region"
        >
          <Tab
            ouiaId="proxmox-vm-type-tab-general"
            eventKey={0}
            title={<TabTitleText>{__('General')}</TabTitleText>}
            aria-label="Default content - general"
          >
            <GeneralTabContent
              general={general}
              fromProfile={fromProfile}
              newVm={newVm}
              nodesMap={nodesMap}
              skippedNodes={skippedNodes}
              isSelectedNodeUnavailable={isSelectedNodeUnavailable}
              poolsMap={poolsMap}
              failedSections={failedSections}
              imagesMap={imagesMap}
              storages={metaStorages}
              provisionMethod={provisionMethodState}
              handleChange={handleChange}
              untemplatable={untemplatable}
              provisionMethodState={provisionMethodState}
            />
          </Tab>

          <Tab
            ouiaId="proxmox-vm-type-tab-advanced"
            eventKey={1}
            title={<TabTitleText>{__('Advanced Options')}</TabTitleText>}
            aria-label="advanced options"
          >
            <PageSection padding={{ default: 'noPadding' }}>
              <Divider component="li" style={{ marginBottom: '2rem' }} />
              {componentMap[general?.type?.value]?.options}
            </PageSection>
          </Tab>

          <Tab
            ouiaId="proxmox-vm-type-tab-hardware"
            eventKey={2}
            title={<TabTitleText>{__('Hardware')}</TabTitleText>}
            aria-label="hardware"
          >
            <PageSection padding={{ default: 'noPadding' }}>
              <Divider component="li" style={{ marginBottom: '2rem' }} />
              {componentMap[general?.type?.value]?.hardware}
            </PageSection>
          </Tab>

          {fromProfile && (
            <Tab
              ouiaId="proxmox-vm-type-tab-network"
              eventKey={3}
              title={<TabTitleText>{__('Network Interfaces')}</TabTitleText>}
              aria-label="Network interface"
            >
              <PageSection padding={{ default: 'noPadding' }}>
                <Divider component="li" style={{ marginBottom: '2rem' }} />
                {componentMap[general?.type?.value]?.network}
              </PageSection>
            </Tab>
          )}

          <Tab
            ouiaId="proxmox-vm-type-tab-storage"
            eventKey={4}
            title={<TabTitleText>{__('Storage')}</TabTitleText>}
            aria-label="storage"
          >
            <PageSection padding={{ default: 'noPadding' }}>
              <Divider component="li" style={{ marginBottom: '2rem' }} />
              {componentMap[general?.type?.value]?.storage}
            </PageSection>
          </Tab>
        </Tabs>
      </div>
    </ProxmoxBiosProvider>
  );
};

ProxmoxVmType.propTypes = {
  vmAttrs: PropTypes.object,
  images: PropTypes.array,
  fromProfile: PropTypes.bool,
  newVm: PropTypes.bool,
  registerComp: PropTypes.bool,
  untemplatable: PropTypes.bool,
  computeResourceId: PropTypes.number,
  canAttachCdromImage: PropTypes.bool,
  propsLoaded: PropTypes.bool,
};

ProxmoxVmType.defaultProps = {
  vmAttrs: {},
  images: [],
  fromProfile: false,
  newVm: false,
  registerComp: false,
  untemplatable: false,
  computeResourceId: null,
  canAttachCdromImage: false,
  propsLoaded: false,
};

export default ProxmoxVmType;
